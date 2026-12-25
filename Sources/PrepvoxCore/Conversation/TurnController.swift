import Foundation
import Observation

public enum TurnState: Equatable, Sendable { case idle, speaking, listening, thinking, paused(String), finished }

@Observable @MainActor public final class TurnController {
    public private(set) var state: TurnState = .idle
    public private(set) var turns: [Turn] = []
    public private(set) var history: ConversationHistory
    public private(set) var currentPhrase = ""
    public private(set) var practice: PracticeLesson?
    public var liveAnswer: String {
        (finals + [partial])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private struct Request {
        let text: String
        let note: TimeNote
        let messages: [Message]
        var marked: MarkedReply?
        var isRepeat = false
        var task: Task<Void, Never>?
        var reply = ""
        var firstTokenAt: TimeInterval?
        var streamDone = false

        func again(isRepeat: Bool = false) -> Request {
            Request(text: text, note: note, messages: messages, marked: marked.map { MarkedReply(allowed: $0.allowed) }, isRepeat: isRepeat)
        }
    }

    private let openingLine: String
    private let clock: InterviewClock
    private let llm: InterviewerLLM
    private let speech: SpeechOutput
    private let recognizer: RecognizerControl
    private let silenceToPrefetch: TimeInterval
    private let silenceToCommit: TimeInterval
    private let describeError: @MainActor (Error) -> String
    private let now: @MainActor () -> TimeInterval

    private var finals: [String] = []
    private var words: [TimedWord] = []
    private var partial = ""
    private var answerStartedAt: TimeInterval?
    private var voiceActive = false
    private var lastVoiceStoppedAt: TimeInterval?
    private var prefetchStarted = false
    private var committedAt: TimeInterval?
    private var acceptsLateText = false

    private var revision = 0
    private var request: Request?
    private var phraseBase = 0
    private var phrases: [String] = []
    private var spoken = 0
    private var splitter = PhraseSplitter()
    private var candidateTurn: Int?
    private var interviewerTurn: Int?
    private var appliedMark: TutorMark?

    public init(history: ConversationHistory, openingLine: String, clock: InterviewClock, practice: PracticeLesson? = nil, llm: InterviewerLLM,
                speech: SpeechOutput, recognizer: RecognizerControl,
                silenceToPrefetch: TimeInterval, silenceToCommit: TimeInterval,
                describeError: @escaping @MainActor (Error) -> String, now: @escaping @MainActor () -> TimeInterval) {
        self.history = history
        self.openingLine = openingLine
        self.clock = clock
        self.practice = practice
        self.llm = llm
        self.speech = speech
        self.recognizer = recognizer
        self.silenceToPrefetch = silenceToPrefetch
        self.silenceToCommit = silenceToCommit
        self.describeError = describeError
        self.now = now
        speech.onPhraseStarted = { [weak self] in self?.phraseStarted($0) }
    }

    public func start() {
        guard state == .idle else { return }
        let time = now()
        turns.append(Turn(id: 0, speaker: .interviewer, text: openingLine, translation: nil, startedAt: time, endedAt: time,
                          interrupted: false, audioFile: nil, words: nil, timings: nil))
        interviewerTurn = 0
        recognizer.setListening(false)
        state = .speaking
        startPlayback()
        enqueue(splitter.append(openingLine) + [splitter.flush()].compactMap { $0 })
        whenPlayed { $0.openingPlayed() }
    }

    public func handle(_ event: ListenerEvent) {
        switch (state, event) {
        case (.idle, _), (.finished, .voiceStarted), (.finished, .voiceStopped): return
        case (.finished, _) where !acceptsLateText: return
        default: break
        }
        switch event {
        case .voiceStarted(let at):
            if state == .listening {
                cancelRequest()
            } else if isAwaitingAudio {
                resumeListening()
            } else {
                return
            }
            voiceActive = true
            answerStartedAt = answerStartedAt ?? at
        case .voiceStopped(let at):
            voiceActive = false
            lastVoiceStoppedAt = at
        case .partial(let text):
            partial = text
            updateCandidateTurn()
        case .final(let text, let newWords):
            finals.append(text)
            words += newWords
            partial = ""
            updateCandidateTurn()
        }
    }

    public func tick() {
        guard state == .listening, !voiceActive, answerStartedAt != nil, !liveAnswer.isEmpty, let lastVoiceStoppedAt else { return }
        let silence = now() - lastVoiceStoppedAt
        if silence >= silenceToPrefetch, !prefetchStarted {
            prefetchStarted = true
            recognizer.commitSegment()
            sendAnswer()
        }
        if silence >= silenceToCommit { commit() }
    }

    public func candidateFinished() {
        guard state == .listening else { return }
        commit()
    }

    public func interrupt() {
        if isAwaitingAudio {
            resumeListening()
            return
        }
        guard state == .speaking || state == .thinking, let interviewerTurn else { return }
        cancelRequest()
        speech.stop()
        closeInterrupted(interviewerTurn)
        let spoken = turns[interviewerTurn].text
        if interviewerTurn == 0 {
            history = ConversationHistory(openingLine: ConversationHistory.interrupted(spoken, mode: history.mode), mode: history.mode)
        } else {
            history.appendInterviewer(spoken, interrupted: true, mark: appliedMark)
        }
        beginListening()
    }

    public func endInterview() {
        guard state != .finished else { return }
        cancelRequest()
        speech.stop()
        recognizer.setListening(false)
        if let interviewerTurn { closeInterrupted(interviewerTurn) }
        if candidateTurn == nil, !liveAnswer.isEmpty {
            recordCandidateTurn(at: now())
            acceptsLateText = true
        }
        state = .finished
    }

    public func retry() {
        guard case .paused = state, let request else { return }
        if candidateTurn == nil { recognizer.setListening(true) }
        send(appliedMark.map { Self.continued(request, mark: $0) } ?? request.again())
        play()
    }

    private static func continued(_ request: Request, mark: TutorMark) -> Request {
        var messages = request.messages
        messages[messages.count - 1].content += "\n\n\(Prompts.practiceRepeatNote(mark))"
        return Request(text: request.text, note: request.note, messages: messages, marked: MarkedReply(allowed: [mark]))
    }

    private func sendAnswer() {
        let text = liveAnswer
        let time = clock.note(elapsed: now())
        let note = practice.map { Prompts.practiceNote($0, time: time) } ?? time
        send(Request(text: text, note: note, messages: history.messages(withCandidate: text, note: note),
                     marked: practice.map { MarkedReply(allowed: $0.allowedMarks(in: note.phase)) }))
    }

    private func send(_ newRequest: Request) {
        revision += 1
        let expected = revision
        let stream = llm.reply(to: newRequest.messages)
        request = newRequest
        request?.task = Task { [weak self] in
            do {
                for try await delta in stream { self?.received(delta, revision: expected) }
                self?.streamFinished(revision: expected)
            } catch {
                self?.streamFailed(error, revision: expected)
            }
        }
    }

    public var isAwaitingAudio: Bool {
        (state == .thinking || state == .speaking) && request != nil && candidateTurn == nil
    }

    private func resumeListening() {
        cancelRequest()
        if !phrases.isEmpty { speech.stop() }
        committedAt = nil
        lastVoiceStoppedAt = nil
        state = .listening
    }

    private func cancelRequest() {
        revision += 1
        request?.task?.cancel()
        request = nil
        prefetchStarted = false
    }

    private func received(_ delta: String, revision expected: Int) {
        guard expected == revision, request != nil else { return }
        if request?.firstTokenAt == nil { request?.firstTokenAt = now() }
        do {
            let spoken = try request?.marked?.spokenText(in: delta) ?? delta
            request?.reply += spoken
            if committedAt != nil { enqueue(splitter.append(spoken)) }
        } catch {
            replyUnusable(error)
        }
    }

    private func streamFinished(revision expected: Int) {
        guard expected == revision, let request else { return }
        guard !request.reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            replyUnusable(LLMError.incomplete)
            return
        }
        self.request?.streamDone = true
        if committedAt != nil { finishStream() }
    }

    private func replyUnusable(_ error: Error) {
        guard let request else { return }
        request.task?.cancel()
        if request.marked != nil, !request.isRepeat {
            send(request.again(isRepeat: true))
        } else {
            streamFailed(error, revision: revision)
            revision += 1
        }
    }

    private func streamFailed(_ error: Error, revision expected: Int) {
        guard expected == revision, request != nil else { return }
        guard committedAt != nil else {
            request = nil
            return
        }
        if !phrases.isEmpty { speech.stop() }
        recognizer.setListening(false)
        state = .paused(describeError(error))
    }

    private func commit() {
        if request == nil { recognizer.commitSegment() }
        if request.map({ Self.normalized($0.text) }) != Self.normalized(liveAnswer) {
            cancelRequest()
            sendAnswer()
        }
        committedAt = now()
        play()
    }

    private static func normalized(_ text: String) -> String {
        text.lowercased()
            .filter { $0.isLetter || $0.isNumber || $0.isWhitespace }
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private func play() {
        guard let request else { return }
        state = .thinking
        startPlayback()
        enqueue(splitter.append(request.reply))
        if request.streamDone { finishStream() }
    }

    private func finishStream() {
        enqueue([splitter.flush()].compactMap { $0 })
        whenPlayed { $0.replyPlayed() }
    }

    private func startPlayback() {
        phraseBase += phrases.count
        phrases = []
        currentPhrase = ""
        spoken = 0
        splitter = PhraseSplitter()
    }

    private func enqueue(_ newPhrases: [String]) {
        for phrase in newPhrases {
            speech.enqueue(phrase)
            phrases.append(phrase)
        }
        if !newPhrases.isEmpty, state == .thinking { state = .speaking }
    }

    private func whenPlayed(_ action: @escaping @MainActor (TurnController) -> Void) {
        let expected = revision
        Task { [weak self, speech] in
            await speech.finish()
            guard let self, self.revision == expected else { return }
            action(self)
        }
    }

    private func phraseStarted(_ global: Int) {
        let local = global - phraseBase
        guard state == .speaking, phrases.indices.contains(local) else { return }
        spoken = max(spoken, local + 1)
        currentPhrase = phrases[local]
        becameAudible()
    }

    private func becameAudible() {
        guard interviewerTurn == nil, let request else { return }
        recognizer.setListening(false)
        let time = now()
        if candidateTurn == nil {
            history.appendCandidate(request.text, note: request.note)
            recordCandidateTurn(at: time)
        }
        interviewerTurn = turns.count
        if let mark = request.marked?.mark, let candidateTurn {
            practice?.apply(mark, in: request.note.phase, answer: request.text, answerTurn: candidateTurn, replyTurn: turns.count)
            appliedMark = mark
        }
        turns.append(Turn(id: turns.count, speaker: .interviewer, text: "", translation: nil, startedAt: time, endedAt: time,
                          interrupted: false, audioFile: nil, words: nil,
                          timings: TurnTimings(lastVoiceAt: lastVoiceStoppedAt, finalTextAt: committedAt,
                                               firstTokenAt: request.firstTokenAt, firstAudioAt: time)))
    }

    private func recordCandidateTurn(at time: TimeInterval) {
        candidateTurn = turns.count
        turns.append(Turn(id: turns.count, speaker: .candidate, text: liveAnswer, translation: nil,
                          startedAt: answerStartedAt ?? time, endedAt: lastVoiceStoppedAt ?? time,
                          interrupted: false, audioFile: nil, words: words,
                          timings: TurnTimings(lastVoiceAt: lastVoiceStoppedAt, finalTextAt: committedAt, firstTokenAt: nil, firstAudioAt: nil)))
    }

    private func updateCandidateTurn() {
        guard let candidateTurn else { return }
        turns[candidateTurn].text = liveAnswer
        turns[candidateTurn].words = words
    }

    private func closeInterrupted(_ turn: Int) {
        turns[turn].text = phrases.prefix(spoken).joined(separator: " ")
        turns[turn].endedAt = now()
        turns[turn].interrupted = true
    }

    private func openingPlayed() {
        if let interviewerTurn { turns[interviewerTurn].endedAt = now() }
        beginListening()
    }

    private func replyPlayed() {
        guard let request else { return }
        becameAudible()
        let reply = request.reply.trimmingCharacters(in: .whitespacesAndNewlines)
        if let interviewerTurn {
            turns[interviewerTurn].text = reply
            turns[interviewerTurn].endedAt = now()
            practice?.markReplyHeard(turn: interviewerTurn)
        }
        history.appendInterviewer(reply, interrupted: false, mark: appliedMark)
        if request.note.phase == .timeUp || practice?.isClosed == true {
            recognizer.setListening(false)
            state = .finished
        } else {
            beginListening()
        }
    }

    private func beginListening() {
        request = nil
        prefetchStarted = false
        committedAt = nil
        candidateTurn = nil
        interviewerTurn = nil
        appliedMark = nil
        finals = []
        words = []
        partial = ""
        answerStartedAt = nil
        voiceActive = false
        lastVoiceStoppedAt = nil
        recognizer.setListening(true)
        state = .listening
    }
}
