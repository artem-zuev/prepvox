import Foundation
import Synchronization
import Testing
@testable import PrepvoxCore

private struct Failure: LocalizedError {
    var errorDescription: String? { "Network is down" }
}

private final class FakeLLM: InterviewerLLM {
    final class Call: Sendable {
        let messages: [Message]
        private let continuation: AsyncThrowingStream<String, Error>.Continuation
        private let cancelled = Mutex(false)

        init(messages: [Message], continuation: AsyncThrowingStream<String, Error>.Continuation) {
            self.messages = messages
            self.continuation = continuation
        }

        var isCancelled: Bool { cancelled.withLock { $0 } }
        func yield(_ text: String) { continuation.yield(text) }
        func finish() { continuation.finish() }
        func fail(_ error: Error) { continuation.finish(throwing: error) }
        func markCancelled() { cancelled.withLock { $0 = true } }
    }

    private let recorded = Mutex<[Call]>([])
    var calls: [Call] { recorded.withLock { $0 } }

    func reply(to history: [Message]) -> AsyncThrowingStream<String, Error> {
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        let call = Call(messages: history, continuation: continuation)
        continuation.onTermination = { if case .cancelled = $0 { call.markCancelled() } }
        recorded.withLock { $0.append(call) }
        return stream
    }
}

@MainActor private final class FakeRecognizer: RecognizerControl {
    private(set) var commits = 0
    private(set) var listening: [Bool] = []
    func commitSegment() { commits += 1 }
    func setListening(_ listening: Bool) { self.listening.append(listening) }
}

@MainActor @Suite final class TurnControllerTests {
    private let opening = "Hello! I'm Anna. Tell me about yourself."
    private let llm = FakeLLM()
    private let speech = FakeSpeech()
    private let recognizer = FakeRecognizer()
    private var time: TimeInterval = 0

    private func makeController(minutes: Int = 30, mode: SessionMode = .interview) -> TurnController {
        let plan = InterviewPlan(blocks: [PlanBlock(title: "Intro", goal: "", minutes: minutes, sampleQuestions: [])], openingLine: opening)
        return TurnController(
            history: ConversationHistory(openingLine: opening, mode: mode), openingLine: opening,
            clock: InterviewClock(plan: plan, durationMinutes: minutes), llm: llm,
            speech: speech, recognizer: recognizer,
            silenceToPrefetch: 0.8, silenceToCommit: 2.0,
            describeError: { "failure: \(($0 as? LocalizedError)?.errorDescription ?? "\($0)")" },
            now: { [unowned self] in self.time }
        )
    }

    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    private func finishSpeech() async {
        await settle()
        speech.completeAll()
        await settle()
    }

    private func listeningController(minutes: Int = 30) async -> TurnController {
        let controller = makeController(minutes: minutes)
        controller.start()
        await finishSpeech()
        return controller
    }

    private func say(_ text: String, from start: TimeInterval, to end: TimeInterval, _ controller: TurnController) {
        controller.handle(.voiceStarted(at: start))
        controller.handle(.final(text, words: []))
        controller.handle(.voiceStopped(at: end))
    }

    private func committedController() async throws -> (TurnController, FakeLLM.Call) {
        let controller = await listeningController()
        say("I am Alex", from: 10, to: 11, controller)
        time = 12.0
        controller.tick()
        time = 14.1
        controller.tick()
        return (controller, try #require(llm.calls.last))
    }

    @Test func openingThenListening() async {
        let controller = makeController()
        controller.start()
        #expect(speech.enqueued == ["Hello!", "I'm Anna.", "Tell me about yourself."])
        #expect(controller.state == .speaking)
        #expect(controller.turns.map(\.text) == [opening])
        #expect(recognizer.listening == [false])
        await finishSpeech()
        #expect(controller.state == .listening)
        #expect(recognizer.listening.last == true)
    }

    @Test func normalTurn() async throws {
        let controller = await listeningController()
        controller.handle(.voiceStarted(at: 10))
        controller.handle(.final("I am Alex", words: [TimedWord(text: "Alex", start: 0.5, end: 0.9, confidence: 0.9)]))
        controller.handle(.voiceStopped(at: 11))
        #expect(controller.liveAnswer == "I am Alex")
        time = 12.0
        controller.tick()
        #expect(recognizer.commits == 1)
        #expect(llm.calls.count == 1)
        let call = try #require(llm.calls.first)
        let last = try #require(call.messages.last)
        #expect(last.role == .user)
        #expect(last.content.contains("I am Alex"))
        #expect(last.content.contains("<time>"))
        time = 12.5
        call.yield("Nice to meet you. ")
        call.yield("What do you do now?")
        call.finish()
        await settle()
        #expect(speech.enqueued.count == 3)
        #expect(controller.state == .listening)
        time = 14.1
        controller.tick()
        #expect(recognizer.commits == 1)
        #expect(llm.calls.count == 1)
        #expect(recognizer.listening == [false, true])
        #expect(Array(speech.enqueued.dropFirst(3)) == ["Nice to meet you.", "What do you do now?"])
        #expect(controller.state == .speaking)
        #expect(controller.history.messages.count == 2)
        time = 14.4
        speech.startPhrase(3)
        #expect(recognizer.listening == [false, true, false])
        #expect(controller.currentPhrase == "Nice to meet you.")
        #expect(controller.history.messages.last == last)
        #expect(controller.turns.map(\.speaker) == [.interviewer, .candidate, .interviewer])
        #expect(controller.turns.map(\.id) == [0, 1, 2])
        let candidate = controller.turns[1]
        #expect(candidate.text == "I am Alex")
        #expect(candidate.words?.map(\.text) == ["Alex"])
        #expect(candidate.startedAt == 10)
        #expect(candidate.endedAt == 11)
        #expect(candidate.timings == TurnTimings(lastVoiceAt: 11, finalTextAt: 14.1, firstTokenAt: nil, firstAudioAt: nil))
        #expect(controller.turns[2].startedAt == 14.4)
        #expect(controller.turns[2].timings == TurnTimings(lastVoiceAt: 11, finalTextAt: 14.1, firstTokenAt: 12.5, firstAudioAt: 14.4))
        speech.startPhrase(4)
        #expect(controller.currentPhrase == "What do you do now?")
        time = 17
        await finishSpeech()
        #expect(controller.state == .listening)
        #expect(recognizer.listening == [false, true, false, true])
        #expect(controller.liveAnswer == "")
        #expect(controller.turns.count == 3)
        #expect(controller.turns[2].text == "Nice to meet you. What do you do now?")
        #expect(controller.turns[2].endedAt == 17)
        #expect(controller.history.messages.last == Message(role: .assistant, content: "Nice to meet you. What do you do now?"))
    }

    @Test func resumeDuringPrefetchCancelsAndMerges() async throws {
        let controller = await listeningController()
        say("I am Alex", from: 10, to: 11, controller)
        time = 12.0
        controller.tick()
        let first = try #require(llm.calls.first)
        await settle()
        controller.handle(.voiceStarted(at: 12.5))
        await settle()
        #expect(first.isCancelled)
        #expect(controller.state == .listening)
        controller.handle(.final("more", words: []))
        controller.handle(.voiceStopped(at: 13))
        time = 14.0
        controller.tick()
        #expect(llm.calls.count == 2)
        #expect(recognizer.commits == 2)
        let second = try #require(llm.calls.last?.messages.last)
        #expect(second.content.hasPrefix("I am Alex more\n\n<time>"))
        #expect(controller.state == .listening)
        time = 16.0
        controller.tick()
        #expect(controller.state == .thinking)
        #expect(llm.calls.count == 2)
    }

    @Test func resumeAfterCommitBeforeAudio() async throws {
        let (controller, first) = try await committedController()
        #expect(controller.state == .thinking)
        let turns = controller.turns
        let history = controller.history
        await settle()
        controller.handle(.voiceStarted(at: 14.3))
        await settle()
        #expect(first.isCancelled)
        #expect(controller.state == .listening)
        #expect(recognizer.listening == [false, true])
        #expect(controller.history == history)
        #expect(controller.turns == turns)
        #expect(controller.liveAnswer == "I am Alex")
        #expect(speech.stops == 0)

        controller.handle(.final("and Bob", words: []))
        controller.handle(.voiceStopped(at: 15))
        time = 17.1
        controller.tick()
        let second = try #require(llm.calls.last)
        #expect(second.messages.last?.content.hasPrefix("I am Alex and Bob\n\n<time>") == true)
        second.yield("Hi Bob. ")
        await settle()
        #expect(controller.state == .speaking)
        controller.handle(.voiceStarted(at: 17.3))
        await settle()
        #expect(second.isCancelled)
        #expect(speech.stops == 1)
        #expect(controller.state == .listening)
        #expect(controller.history == history)
        #expect(controller.turns == turns)
    }

    @Test func cancelledStreamIgnored() async throws {
        let controller = await listeningController()
        say("I am Alex", from: 10, to: 11, controller)
        time = 12.0
        controller.tick()
        let old = try #require(llm.calls.first)
        old.yield("Old. ")
        await settle()
        controller.handle(.voiceStarted(at: 12.5))
        controller.handle(.voiceStopped(at: 13))
        time = 15.1
        controller.tick()
        await settle()
        old.yield("Older. ")
        old.finish()
        await settle()
        #expect(llm.calls.count == 2)
        #expect(speech.enqueued.count == 3)
        #expect(controller.state == .thinking)
        #expect(controller.history.messages.count == 2)
        #expect(controller.turns.count == 1)
    }

    @Test func finishedButtonCommitsImmediately() async throws {
        let controller = await listeningController()
        controller.handle(.voiceStarted(at: 10))
        controller.handle(.partial("Short answer"))
        time = 10.2
        controller.candidateFinished()
        #expect(recognizer.commits == 1)
        #expect(llm.calls.count == 1)
        let call = try #require(llm.calls.first)
        #expect(call.messages.last?.content.hasPrefix("Short answer\n\n<time>") == true)
        #expect(controller.state == .thinking)
        #expect(recognizer.listening == [false, true])
        call.yield("Got it. Next")
        await settle()
        #expect(Array(speech.enqueued.dropFirst(3)) == ["Got it."])
        #expect(controller.state == .speaking)
    }

    @Test func interruptTruncatesHistory() async throws {
        let (controller, call) = try await committedController()
        call.yield("First point. Second point. Third point.")
        call.finish()
        await settle()
        #expect(Array(speech.enqueued.dropFirst(3)) == ["First point.", "Second point.", "Third point."])
        speech.startPhrase(3)
        speech.startPhrase(4)
        time = 16
        controller.interrupt()
        await settle()
        #expect(speech.stops == 1)
        #expect(controller.history.messages.last == Message(role: .assistant, content: "First point. Second point. [interrupted by the candidate]"))
        let turn = try #require(controller.turns.last)
        #expect(turn.speaker == .interviewer)
        #expect(turn.interrupted)
        #expect(turn.text == "First point. Second point.")
        #expect(turn.endedAt == 16)
        #expect(controller.state == .listening)
        #expect(recognizer.listening.last == true)
        #expect(controller.liveAnswer == "")
    }

    @Test func interruptOpeningTruncatesHistory() async {
        let controller = makeController()
        controller.start()
        speech.startPhrase(0)
        controller.interrupt()
        await settle()
        #expect(speech.stops == 1)
        #expect(controller.turns.map(\.text) == ["Hello!"])
        #expect(controller.turns.first?.interrupted == true)
        #expect(controller.history.messages == [
            Message(role: .user, content: "[Interview starts]"),
            Message(role: .assistant, content: "Hello! [interrupted by the candidate]"),
        ])
        #expect(controller.state == .listening)
    }

    @Test func interruptOpeningKeepsLessonMode() async {
        let controller = makeController(mode: .lesson)
        controller.start()
        speech.startPhrase(0)
        controller.interrupt()
        await settle()
        #expect(controller.history.messages.first == Message(role: .user, content: "[Lesson starts]"))
        #expect(controller.history.mode == .lesson)
    }

    @Test func wrapUpAndTimeUp() async throws {
        let controller = await listeningController(minutes: 10)
        say("My last project", from: 530, to: 538, controller)
        time = 540
        controller.candidateFinished()
        let wrapUp = try #require(llm.calls.last)
        #expect(wrapUp.messages.last?.content.contains("Move to your closing question.") == true)
        wrapUp.yield("Any questions for me?")
        wrapUp.finish()
        await settle()
        speech.startPhrase(3)
        await finishSpeech()
        #expect(controller.state == .listening)

        say("No, thanks", from: 600, to: 603, controller)
        time = 605
        controller.candidateFinished()
        let timeUp = try #require(llm.calls.last)
        #expect(llm.calls.count == 2)
        #expect(timeUp.messages.last?.content.contains("Time is up") == true)
        timeUp.yield("Thank you, goodbye.")
        timeUp.finish()
        await settle()
        speech.startPhrase(4)
        await finishSpeech()
        #expect(controller.state == .finished)
        #expect(recognizer.listening.last == false)
        #expect(controller.history.messages.last == Message(role: .assistant, content: "Thank you, goodbye."))
        #expect(controller.turns.map(\.speaker) == [.interviewer, .candidate, .interviewer, .candidate, .interviewer])
    }

    @Test func llmErrorAfterCommitPausesAndRetryResumes() async throws {
        let (controller, failed) = try await committedController()
        await settle()
        failed.fail(Failure())
        await settle()
        #expect(controller.state == .paused("failure: Network is down"))
        #expect(recognizer.listening == [false, true, false])
        #expect(controller.history.messages.count == 2)
        controller.retry()
        #expect(recognizer.listening == [false, true, false, true])
        #expect(llm.calls.count == 2)
        let retried = try #require(llm.calls.last)
        #expect(retried.messages == failed.messages)
        #expect(controller.state == .thinking)
        retried.yield("Sorry about that. ")
        await settle()
        #expect(Array(speech.enqueued.dropFirst(3)) == ["Sorry about that."])
        #expect(controller.state == .speaking)
    }

    @Test func speculativeErrorIsDroppedSilently() async throws {
        let controller = await listeningController()
        say("I am Alex", from: 10, to: 11, controller)
        time = 12.0
        controller.tick()
        try #require(llm.calls.first).fail(Failure())
        await settle()
        time = 12.5
        controller.tick()
        #expect(controller.state == .listening)
        #expect(llm.calls.count == 1)
        time = 13.1
        controller.tick()
        #expect(controller.state == .thinking)
        #expect(llm.calls.count == 2)
        #expect(recognizer.commits == 2)
    }

    @Test func lateFinalAttachesToPreviousCandidateTurn() async throws {
        let controller = await listeningController()
        controller.handle(.voiceStarted(at: 10))
        controller.handle(.final("I work with Java", words: []))
        controller.handle(.partial("and Kaf"))
        controller.handle(.voiceStopped(at: 11))
        time = 11.5
        controller.candidateFinished()
        let call = try #require(llm.calls.last)
        #expect(call.messages.last?.content.hasPrefix("I work with Java and Kaf\n\n") == true)
        call.yield("Why Kafka? ")
        await settle()
        speech.startPhrase(3)
        let history = controller.history
        #expect(controller.turns[1].text == "I work with Java and Kaf")
        let word = TimedWord(text: "Kafka", start: 1.2, end: 1.6, confidence: 0.8)
        controller.handle(.final("and Kafka", words: [word]))
        #expect(controller.turns[1].text == "I work with Java and Kafka")
        #expect(controller.turns[1].words == [word])
        #expect(controller.history == history)
        #expect(controller.turns.count == 3)
    }

    @Test func endInterviewStopsEverything() async throws {
        let (controller, call) = try await committedController()
        call.yield("Tell me more. About Kafka. ")
        await settle()
        speech.startPhrase(3)
        time = 15
        controller.endInterview()
        await settle()
        #expect(speech.stops == 1)
        #expect(call.isCancelled)
        #expect(recognizer.listening.last == false)
        #expect(controller.state == .finished)
        #expect(controller.turns.last?.text == "Tell me more.")
        #expect(controller.turns.last?.interrupted == true)
        let turns = controller.turns
        let history = controller.history
        let listening = recognizer.listening
        controller.handle(.voiceStarted(at: 16))
        controller.handle(.final("Hello?", words: []))
        controller.handle(.voiceStopped(at: 17))
        time = 30
        controller.tick()
        controller.candidateFinished()
        controller.interrupt()
        controller.retry()
        speech.startPhrase(4)
        await finishSpeech()
        #expect(controller.state == .finished)
        #expect(controller.turns == turns)
        #expect(controller.history == history)
        #expect(recognizer.listening == listening)
        #expect(llm.calls.count == 1)
        #expect(speech.stops == 1)
    }

    @Test func endInterviewRecordsPendingAnswer() async {
        let controller = await listeningController()
        say("I would use a queue", from: 10, to: 12, controller)
        time = 12.3
        controller.endInterview()
        #expect(controller.state == .finished)
        #expect(controller.turns.map(\.speaker) == [.interviewer, .candidate])
        #expect(controller.turns.last?.text == "I would use a queue")
        #expect(controller.turns.last?.startedAt == 10)
        #expect(controller.turns.last?.endedAt == 12)
        #expect(controller.history == ConversationHistory(openingLine: opening))
    }

    @Test func lateFinalAfterEndUpdatesRecordedAnswer() async {
        let controller = await listeningController()
        controller.handle(.voiceStarted(at: 10))
        controller.handle(.partial("I would use a"))
        time = 12
        controller.endInterview()
        #expect(controller.state == .finished)
        #expect(controller.turns.map(\.speaker) == [.interviewer, .candidate])
        #expect(controller.turns.last?.text == "I would use a")
        let enqueued = speech.enqueued
        controller.handle(.final("I would use a queue", words: [TimedWord(text: "queue", start: 1.0, end: 1.4, confidence: 0.8)]))
        #expect(controller.turns.count == 2)
        #expect(controller.turns.last?.text == "I would use a queue")
        #expect(controller.turns.last?.words?.map(\.text) == ["queue"])
        controller.handle(.voiceStarted(at: 13))
        controller.handle(.voiceStopped(at: 14))
        time = 20
        controller.tick()
        controller.candidateFinished()
        await settle()
        #expect(controller.state == .finished)
        #expect(controller.turns.count == 2)
        #expect(llm.calls.isEmpty)
        #expect(speech.enqueued == enqueued)
    }

    @Test func awaitingAudioUntilFirstPhrase() async throws {
        let controller = makeController()
        controller.start()
        #expect(controller.state == .speaking)
        #expect(!controller.isAwaitingAudio)
        await finishSpeech()
        say("I am Alex", from: 10, to: 11, controller)
        time = 11.5
        controller.candidateFinished()
        let call = try #require(llm.calls.last)
        call.yield("Nice to meet you. ")
        await settle()
        #expect(controller.state == .speaking)
        #expect(controller.isAwaitingAudio)
        speech.startPhrase(3)
        #expect(controller.state == .speaking)
        #expect(!controller.isAwaitingAudio)
    }

    @Test func globalPhraseIndexAcrossReplies() async throws {
        let (controller, first) = try await committedController()
        first.yield("A one. A two. A three.")
        first.finish()
        await settle()
        #expect(Array(speech.enqueued.dropFirst(3)) == ["A one.", "A two.", "A three."])
        speech.startPhrase(3)
        await finishSpeech()
        #expect(controller.state == .listening)

        say("Second answer", from: 20, to: 21, controller)
        time = 21.5
        controller.candidateFinished()
        let second = try #require(llm.calls.last)
        second.yield("B one. B two. ")
        await settle()
        #expect(Array(speech.enqueued.dropFirst(6)) == ["B one.", "B two."])
        speech.startPhrase(5)
        #expect(controller.currentPhrase == "")
        #expect(controller.turns.count == 3)
        speech.startPhrase(6)
        #expect(controller.currentPhrase == "B one.")
        #expect(controller.turns.count == 5)
        #expect(controller.turns[3].text == "Second answer")
        speech.startPhrase(7)
        #expect(controller.currentPhrase == "B two.")
        controller.interrupt()
        #expect(controller.history.messages.last == Message(role: .assistant, content: "B one. B two. [interrupted by the candidate]"))
    }

    @Test func newReplyClearsSubtitle() async throws {
        let (controller, first) = try await committedController()
        first.yield("A one.")
        first.finish()
        await settle()
        speech.startPhrase(3)
        #expect(controller.currentPhrase == "A one.")
        await finishSpeech()
        #expect(controller.state == .listening)

        say("Second answer", from: 20, to: 21, controller)
        time = 21.5
        controller.candidateFinished()
        #expect(controller.currentPhrase == "")
        let second = try #require(llm.calls.last)
        second.yield("B one. ")
        await settle()
        #expect(controller.state == .speaking)
        #expect(controller.currentPhrase == "")
        speech.startPhrase(4)
        #expect(controller.currentPhrase == "B one.")
    }

    @Test func interruptBeforeAudioWaitsForCandidate() async throws {
        let (controller, call) = try await committedController()
        #expect(controller.state == .thinking)
        controller.interrupt()
        await settle()
        #expect(call.isCancelled)
        #expect(controller.state == .listening)
        time = 20
        controller.tick()
        #expect(controller.state == .listening)
        #expect(llm.calls.count == 1)
        controller.handle(.voiceStarted(at: 21))
        controller.handle(.final("and more", words: []))
        controller.handle(.voiceStopped(at: 22))
        time = 24.1
        controller.tick()
        #expect(controller.state == .thinking)
        #expect(llm.calls.last?.messages.last?.content.hasPrefix("I am Alex and more\n\n") == true)
    }

    @Test func inFlightStaleDeltaDropped() async throws {
        let controller = await listeningController()
        say("I am Alex", from: 10, to: 11, controller)
        time = 12.0
        controller.tick()
        let old = try #require(llm.calls.first)
        await settle()
        old.yield("Old. ")
        controller.handle(.voiceStarted(at: 12.5))
        controller.handle(.voiceStopped(at: 13))
        time = 13.2
        controller.candidateFinished()
        await settle()
        #expect(llm.calls.count == 2)
        #expect(controller.state == .thinking)
        #expect(speech.enqueued.count == 3)
        try #require(llm.calls.last).yield("New. ")
        await settle()
        #expect(Array(speech.enqueued.dropFirst(3)) == ["New."])
    }

    @Test func staleOpeningCompletionIgnored() async {
        let controller = makeController()
        controller.start()
        await settle()
        speech.startPhrase(0)
        controller.interrupt()
        controller.handle(.voiceStarted(at: 1))
        controller.handle(.final("Hi", words: []))
        await settle()
        #expect(controller.state == .listening)
        #expect(controller.liveAnswer == "Hi")
    }

    @Test func commitResendsWhenFinalChangedText() async throws {
        let controller = await listeningController()
        controller.handle(.voiceStarted(at: 10))
        controller.handle(.partial("I am Al"))
        controller.handle(.voiceStopped(at: 11))
        time = 12.0
        controller.tick()
        let speculative = try #require(llm.calls.first)
        #expect(speculative.messages.last?.content.hasPrefix("I am Al\n\n") == true)
        await settle()
        controller.handle(.final("I am Alex", words: []))
        time = 14.1
        controller.tick()
        await settle()
        #expect(speculative.isCancelled)
        #expect(llm.calls.count == 2)
        #expect(recognizer.commits == 1)
        #expect(llm.calls.last?.messages.last?.content.hasPrefix("I am Alex\n\n") == true)
        #expect(controller.state == .thinking)
    }

    @Test func noiseWithoutWordsDoesNotAutoCommit() async throws {
        let controller = await listeningController()
        controller.handle(.voiceStarted(at: 10))
        controller.handle(.voiceStopped(at: 10.3))
        time = 11.2
        controller.tick()
        time = 13
        controller.tick()
        #expect(controller.state == .listening)
        #expect(llm.calls.isEmpty)
        #expect(recognizer.commits == 0)
        controller.candidateFinished()
        #expect(controller.state == .thinking)
        #expect(recognizer.commits == 1)
        #expect(llm.calls.last?.messages.last?.content.hasPrefix("[The candidate said nothing]") == true)
    }

    @Test func emptyReplyPausesAndRetryAsksAgain() async throws {
        let (controller, call) = try await committedController()
        call.yield("  ")
        call.finish()
        await settle()
        #expect(controller.state == .paused("failure: \(LLMError.incomplete)"))
        #expect(controller.turns.map(\.speaker) == [.interviewer])
        controller.retry()
        #expect(llm.calls.count == 2)
        #expect(llm.calls.last?.messages.last?.content.hasPrefix("I am Alex\n\n<time>") == true)
        llm.calls.last?.yield("Nice to meet you.")
        llm.calls.last?.finish()
        await finishSpeech()
        #expect(controller.state == .listening)
        #expect(controller.turns.map(\.text).suffix(2) == ["I am Alex", "Nice to meet you."])
    }

    @Test func emptyPrefetchedReplyIsAskedAgainOnCommit() async throws {
        let controller = await listeningController()
        say("I am Alex", from: 10, to: 11, controller)
        time = 12
        controller.tick()
        llm.calls.last?.finish()
        await settle()
        #expect(controller.state == .listening)
        controller.candidateFinished()
        #expect(llm.calls.count == 2)
        #expect(controller.state == .thinking)
    }

    @Test func commitKeepsPrefetchWhenOnlyPunctuationChanged() async throws {
        let controller = await listeningController()
        controller.handle(.voiceStarted(at: 10))
        controller.handle(.partial("i am alex"))
        controller.handle(.voiceStopped(at: 11))
        time = 12.0
        controller.tick()
        let speculative = try #require(llm.calls.first)
        await settle()
        controller.handle(.final("I am Alex.", words: []))
        time = 14.1
        controller.tick()
        await settle()
        #expect(llm.calls.count == 1)
        #expect(!speculative.isCancelled)
        #expect(controller.state == .thinking)
    }
}
