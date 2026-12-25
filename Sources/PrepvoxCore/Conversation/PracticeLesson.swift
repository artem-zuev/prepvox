enum TutorAction: Equatable, Sendable {
    case ask(questionId: Int)
    case explain
    case clarify
    case answer
    case close
}

public struct PracticeLesson: Equatable, Sendable {
    public let plan: PracticePlan
    public private(set) var attempts: [PracticeAttempt] = []
    public private(set) var current: Int?
    private(set) var stage = PracticeStage.firstAnswer
    private(set) var askedToClarify = false

    public init(plan: PracticePlan) {
        self.plan = plan
        current = plan.questions.first?.id
    }

    public var cardOnScreen: Int? {
        attempts.last { $0.cardShown }?.questionId
    }

    var isClosed: Bool { current == nil }

    func action(for mark: TutorMark, in phase: TimePhase) -> TutorAction? {
        guard let current else { return mark == .question ? .close : nil }
        switch mark {
        case .question:
            return phase == .timeUp ? .close : .answer
        case .unclear:
            if phase == .timeUp { return .close }
            return askedToClarify ? nil : .clarify
        case .partial where stage == .firstAnswer && phase != .timeUp, .incorrect where stage == .firstAnswer && phase != .timeUp:
            return .explain
        case .correct, .partial, .incorrect:
            guard phase == .normal, let next = question(after: current) else { return .close }
            return .ask(questionId: next.id)
        }
    }

    func allowedMarks(in phase: TimePhase) -> Set<TutorMark> {
        Set(TutorMark.allCases.filter { action(for: $0, in: phase) != nil })
    }

    mutating func apply(_ mark: TutorMark, in phase: TimePhase, answer: String, answerTurn: Int, replyTurn: Int) {
        guard let action = action(for: mark, in: phase) else { return }
        if let current {
            attempts.append(PracticeAttempt(
                questionId: current, stage: stage, answerTurn: answerTurn, replyTurn: replyTurn, answer: answer, mark: mark,
                cardShown: stage == .firstAnswer && (mark == .partial || mark == .incorrect), replyHeard: false
            ))
        }
        switch action {
        case .ask(let questionId): move(to: questionId)
        case .explain:
            stage = .check
            askedToClarify = false
        case .clarify: askedToClarify = true
        case .answer: break
        case .close: move(to: nil)
        }
    }

    mutating func markReplyHeard(turn: Int) {
        guard let last = attempts.indices.last, attempts[last].replyTurn == turn else { return }
        attempts[last].replyHeard = true
    }

    private mutating func move(to questionId: Int?) {
        current = questionId
        stage = .firstAnswer
        askedToClarify = false
    }

    private func question(after id: Int) -> PracticeQuestion? {
        plan.questions.drop { $0.id != id }.dropFirst().first
    }
}
