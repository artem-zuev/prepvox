import Foundation
import Testing
@testable import PrepvoxCore

@MainActor @Suite final class PracticeControllerTests {
    private let llm = FakeLLM()
    private let speech = FakeSpeech()
    private let recognizer = FakeRecognizer()
    private var time: TimeInterval = 0

    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    private func finishSpeech() async {
        await settle()
        speech.completeAll()
        await settle()
    }

    private func listeningController(lesson: PracticeLesson = makeLesson()) async -> TurnController {
        let controller = TurnController(
            history: ConversationHistory(openingLine: practicePlan.openingLine, mode: .practice), openingLine: practicePlan.openingLine,
            clock: InterviewClock(plan: nil, durationMinutes: 30, mode: .practice), practice: lesson, llm: llm,
            speech: speech, recognizer: recognizer, silenceToPrefetch: 0.8, silenceToCommit: 2.0,
            describeError: { "failure: \($0)" }, now: { [unowned self] in self.time }
        )
        controller.start()
        await finishSpeech()
        return controller
    }

    private func say(_ text: String, _ controller: TurnController) {
        controller.handle(.voiceStarted(at: time))
        controller.handle(.final(text, words: []))
        controller.handle(.voiceStopped(at: time + 1))
        time += 1
    }

    private func answer(_ text: String, _ controller: TurnController) throws -> FakeLLM.Call {
        say(text, controller)
        controller.candidateFinished()
        return try #require(llm.calls.last)
    }

    private func respond(_ call: FakeLLM.Call, _ text: String) async {
        call.yield(text)
        call.finish()
        await settle()
        speech.startPhrase(speech.enqueued.count - 1)
        await finishSpeech()
    }

    private func isPaused(_ controller: TurnController) -> Bool {
        if case .paused = controller.state { true } else { false }
    }

    @Test func markMovesTheLessonAndIsNeverSpoken() async throws {
        let controller = await listeningController()
        let call = try answer("A log", controller)
        #expect(call.messages.last?.content.contains("Current question 1") == true)
        call.yield("[corr")
        await settle()
        #expect(controller.state == .thinking)
        call.yield("ect]\nRight. How is order")
        call.yield(" kept?")
        call.finish()
        await settle()
        #expect(Array(speech.enqueued.dropFirst(2)) == ["Right.", "How is order kept?"])
        #expect(controller.practice?.current == 1)
        speech.startPhrase(2)
        #expect(controller.practice?.current == 2)
        #expect(controller.practice?.attempts == [
            PracticeAttempt(questionId: 1, stage: .firstAnswer, answerTurn: 1, replyTurn: 2, answer: "A log", mark: .correct, cardShown: false, replyHeard: false),
        ])
        await finishSpeech()
        #expect(controller.state == .listening)
        #expect(controller.turns.last?.text == "Right. How is order kept?")
        #expect(controller.practice?.attempts.first?.replyHeard == true)
        #expect(controller.history.messages.last == Message(role: .assistant, content: "[correct]\nRight. How is order kept?"))
    }

    @Test func wrongAnswerIsCheckedAndTheLessonGoesOn() async throws {
        let controller = await listeningController()
        await respond(try answer("No idea", controller), "[incorrect]\nA partition is a log. So what keeps order?")
        #expect(controller.practice?.stage == .check)
        #expect(controller.practice?.attempts.last?.cardShown == true)
        let check = try answer("The partition", controller)
        #expect(check.messages.last?.content.contains("you asked a check question") == true)
        await respond(check, "[correct]\nYes. How is order kept?")
        #expect(controller.practice?.current == 2)
        #expect(controller.practice?.attempts.result(of: 1) == .afterExplanation)
    }

    @Test func cancelledPrefetchLeavesNoTrace() async throws {
        let controller = await listeningController()
        let lesson = controller.practice
        let history = controller.history
        say("A log", controller)
        time += 1
        controller.tick()
        let prefetched = try #require(llm.calls.last)
        prefetched.yield("[correct]\nRight. ")
        await settle()
        #expect(controller.practice == lesson)
        controller.handle(.voiceStarted(at: time))
        await settle()
        #expect(prefetched.isCancelled)
        #expect(controller.practice == lesson)
        #expect(controller.history == history)
        #expect(speech.enqueued.count == 2)
    }

    @Test func replyCancelledBeforeItIsHeardLeavesNoTrace() async throws {
        let controller = await listeningController()
        let lesson = controller.practice
        let call = try answer("A log", controller)
        call.yield("[incorrect]\nNot quite. ")
        await settle()
        #expect(controller.state == .speaking)
        controller.interrupt()
        await settle()
        #expect(controller.practice == lesson)
        #expect(controller.state == .listening)
    }

    @Test(arguments: ["Right. Next?", "[great]\nRight.", "[correct]\n"]) func unusableReplyIsAskedAgainOnce(_ bad: String) async throws {
        let controller = await listeningController()
        let first = try answer("A log", controller)
        first.yield(bad)
        first.finish()
        await settle()
        #expect(llm.calls.count == 2)
        #expect(controller.state == .thinking)
        #expect(speech.enqueued.count == 2)
        let second = try #require(llm.calls.last)
        #expect(second.messages == first.messages)
        await respond(second, "[correct]\nRight.")
        #expect(controller.practice?.current == 2)
        #expect(controller.practice?.attempts.count == 1)
    }

    @Test func secondUnusableReplyPausesUntilRetry() async throws {
        let controller = await listeningController()
        try answer("A log", controller).yield("No mark at all.")
        await settle()
        let second = try #require(llm.calls.last)
        second.yield("Again no mark.")
        await settle()
        #expect(second.isCancelled)
        #expect(isPaused(controller))
        #expect(llm.calls.count == 2)
        #expect(speech.enqueued.count == 2)
        #expect(controller.practice == makeLesson())
        controller.retry()
        #expect(controller.state == .thinking)
        await respond(try #require(llm.calls.last), "[correct]\nRight.")
        #expect(llm.calls.count == 3)
        #expect(controller.practice?.current == 2)
    }

    @Test func markThatIsNotAllowedNowIsAskedAgain() async throws {
        let controller = await listeningController(lesson: makeLesson([.unclear]))
        try answer("Mumble", controller).yield("[unclear]\nSorry?")
        await settle()
        #expect(llm.calls.count == 2)
        #expect(controller.practice?.attempts.count == 1)
    }

    @Test func unusablePrefetchIsAskedAgainBeforeTheAnswerEnds() async throws {
        let controller = await listeningController()
        say("A log", controller)
        time += 1
        controller.tick()
        try #require(llm.calls.last).yield("No mark.")
        await settle()
        #expect(llm.calls.count == 2)
        #expect(controller.state == .listening)
        try #require(llm.calls.last).yield("[correct]\nRight. ")
        await settle()
        controller.candidateFinished()
        #expect(llm.calls.count == 2)
        #expect(Array(speech.enqueued.dropFirst(2)) == ["Right."])
    }

    @Test func interruptedExplanationKeepsTheCardAndTheStage() async throws {
        let controller = await listeningController()
        let call = try answer("No idea", controller)
        call.yield("[incorrect]\nNot quite. A partition is a log. ")
        await settle()
        speech.startPhrase(2)
        controller.interrupt()
        #expect(controller.state == .listening)
        #expect(controller.practice?.stage == .check)
        #expect(controller.practice?.attempts.last?.cardShown == true)
        #expect(controller.practice?.attempts.last?.replyHeard == false)
        #expect(controller.history.messages.last?.content == "[incorrect]\nNot quite. [interrupted by the candidate]")
        let next = try answer("I see", controller)
        #expect(next.messages.last?.content.contains("you asked a check question") == true)
    }

    @Test func lateTextChangesTheTurnButNotTheJournal() async throws {
        let controller = await listeningController()
        controller.handle(.voiceStarted(at: 1))
        controller.handle(.partial("A lock"))
        controller.candidateFinished()
        try #require(llm.calls.last).yield("[correct]\nRight. ")
        await settle()
        speech.startPhrase(2)
        controller.handle(.final("A log", words: []))
        #expect(controller.turns[1].text == "A log")
        #expect(controller.practice?.attempts.first?.answer == "A lock")
    }

    @Test func errorInTheMiddleOfAReplyKeepsItsMark() async throws {
        let controller = await listeningController()
        let call = try answer("No idea", controller)
        call.yield("[incorrect]\nNot quite. ")
        await settle()
        speech.startPhrase(2)
        call.fail(Failure())
        await settle()
        #expect(isPaused(controller))
        controller.retry()
        let retried = try #require(llm.calls.last)
        #expect(retried.messages.last?.content.hasSuffix("You already judged this answer as [incorrect]: use the same mark and give your whole reply again.</time>") == true)
        retried.yield("[correct]\nRight.")
        await settle()
        #expect(llm.calls.count == 3)
        await respond(try #require(llm.calls.last), "[incorrect]\nNot quite. A partition is a log.")
        #expect(controller.state == .listening)
        #expect(controller.practice?.attempts.map(\.mark) == [.incorrect])
        #expect(controller.practice?.attempts.first?.replyHeard == true)
        #expect(controller.history.messages.last?.content == "[incorrect]\nNot quite. A partition is a log.")
    }

    @Test func lastAnswerFinishesTheLesson() async throws {
        let controller = await listeningController(lesson: makeLesson([.correct, .correct]))
        let call = try answer("It cleans regions", controller)
        #expect(call.messages.last?.content.contains("Then close the lesson") == true)
        await respond(call, "[correct]\nRight. Goodbye.")
        #expect(controller.state == .finished)
        #expect(recognizer.listening.last == false)
    }

    @Test func littleTimeFinishesTheLessonAfterTheCurrentQuestion() async throws {
        let controller = await listeningController()
        time = 28 * 60
        await respond(try answer("No idea", controller), "[incorrect]\nA partition is a log. What keeps order?")
        #expect(controller.state == .listening)
        await respond(try answer("The partition", controller), "[correct]\nYes. Goodbye.")
        #expect(controller.state == .finished)
        #expect(controller.practice?.attempts.count == 2)
    }

    @Test func timeUpFinishesTheLesson() async throws {
        let controller = await listeningController()
        time = 31 * 60
        await respond(try answer("Can you repeat?", controller), "[question]\nTime is up. Goodbye.")
        #expect(controller.state == .finished)
        #expect(controller.practice?.attempts.result(of: 1) == nil)
    }

    @Test func interruptedGoodbyeLetsTheCandidateSayOneMoreThing() async throws {
        let controller = await listeningController(lesson: makeLesson([.correct, .correct]))
        let call = try answer("It cleans regions", controller)
        call.yield("[correct]\nRight. Goodbye. ")
        await settle()
        speech.startPhrase(2)
        controller.interrupt()
        #expect(controller.state == .listening)
        await respond(try answer("Thanks", controller), "[question]\nGood luck.")
        #expect(controller.state == .finished)
        #expect(controller.practice?.attempts.count == 1 + 2)
    }
}
