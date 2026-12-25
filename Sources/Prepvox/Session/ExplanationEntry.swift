import Foundation
import PrepvoxCore

struct ExplanationEntry: Equatable, Identifiable {
    enum State: Equatable {
        case writing
        case failed(String)
        case ready(String)
    }

    var question: StudyGuideQuestion
    var state: State

    var id: UUID { question.id }

    var explanation: StudyGuideExplanation? {
        if case .ready(let answer) = state { StudyGuideExplanation(question: question, answer: answer) } else { nil }
    }
}
