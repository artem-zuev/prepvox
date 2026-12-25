import Foundation

public enum PracticeSource: Codable, Equatable, Sendable {
    case studyGuide(interviewId: UUID, title: String, topics: [String])
    case ownTopics(text: String)
}

public struct PracticeRubric: Codable, Equatable, Sendable {
    var keyPoints: [String]
    var alternatives: [String]
    var mistakes: [String]

    enum CodingKeys: String, CodingKey {
        case keyPoints = "key_points"
        case alternatives, mistakes
    }
}

public struct PracticeQuestion: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var question: String
    var rubric: PracticeRubric
    public var card: String
}

public struct PracticeTopic: Codable, Equatable, Sendable {
    public var title: String
    public var questions: [PracticeQuestion]
}

public struct PracticePlan: Codable, Equatable, Sendable {
    public var topics: [PracticeTopic]
    public var openingLine: String

    public var questions: [PracticeQuestion] { topics.flatMap(\.questions) }

    enum CodingKeys: String, CodingKey {
        case topics
        case openingLine = "opening_line"
    }
}

public enum TutorMark: String, Codable, CaseIterable, Sendable {
    case correct, partial, incorrect, unclear, question

    var isGrade: Bool { self == .correct || self == .partial || self == .incorrect }
}

public enum PracticeStage: String, Codable, Sendable {
    case firstAnswer = "first_answer"
    case check
}

public struct PracticeAttempt: Codable, Equatable, Sendable {
    public var questionId: Int
    public var stage: PracticeStage
    public var answerTurn: Int
    public var replyTurn: Int
    public var answer: String
    public var mark: TutorMark
    public var cardShown: Bool
    public var replyHeard: Bool

    enum CodingKeys: String, CodingKey {
        case stage, answer, mark
        case questionId = "question_id"
        case answerTurn = "answer_turn"
        case replyTurn = "reply_turn"
        case cardShown = "card_shown"
        case replyHeard = "reply_heard"
    }
}

public enum PracticeResult: Equatable, Sendable {
    case unaided, afterExplanation, review
}

public struct Practice: Codable, Equatable, Sendable {
    public var source: PracticeSource
    public var plan: PracticePlan?
    public var attempts: [PracticeAttempt]

    public init(source: PracticeSource) {
        self.source = source
        attempts = []
    }
}

extension [PracticeAttempt] {
    public func result(of questionId: Int) -> PracticeResult? {
        let grades = filter { $0.questionId == questionId && $0.mark.isGrade }
        guard let last = grades.last else { return nil }
        guard last.mark == .correct else { return .review }
        return last.stage == .check ? .afterExplanation : .unaided
    }

    public func grade(ofAnswer turn: Int) -> TutorMark? {
        first { $0.answerTurn == turn && $0.mark.isGrade }?.mark
    }
}

public enum SessionPlan: Equatable, Sendable {
    case conversation(InterviewPlan)
    case practice(PracticePlan)

    public var openingLine: String {
        switch self {
        case .conversation(let plan): plan.openingLine
        case .practice(let plan): plan.openingLine
        }
    }
}

extension Interview {
    public var sessionPlan: SessionPlan? {
        get { practice.map { $0.plan.map(SessionPlan.practice) } ?? plan.map(SessionPlan.conversation) }
        set {
            switch newValue {
            case .conversation(let plan)?: self.plan = plan
            case .practice(let plan)?: practice?.plan = plan
            case nil:
                plan = nil
                practice?.plan = nil
            }
        }
    }
}
