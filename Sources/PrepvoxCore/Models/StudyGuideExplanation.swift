public struct StudyGuideExplanation: Codable, Equatable, Sendable {
    public let question: StudyGuideQuestion
    public let answer: String

    public init(question: StudyGuideQuestion, answer: String) {
        self.question = question
        self.answer = answer
    }
}
