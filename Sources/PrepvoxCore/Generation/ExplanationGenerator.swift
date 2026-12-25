public struct ExplanationGenerator: Sendable {
    private let client: any LLMClient

    public init(client: any LLMClient) {
        self.client = client
    }

    public func explain(_ question: StudyGuideQuestion, guide: String, explanations: [StudyGuideExplanation],
                        setup: InterviewSetup, model: ModelChoice) async throws -> StudyGuideExplanation {
        let instruction = Prompts.explanationInstruction(question, document: StudyGuideDocument(guide), explanations: explanations, setup: setup)
        let answer = try await client.markdown(MessageRequest(
            model: model.model,
            maxTokens: 16000,
            system: Prompts.explanationSystem,
            messages: [Message(role: .user, content: instruction)],
            effort: model.effort.rawValue
        ))
        return StudyGuideExplanation(question: question, answer: answer)
    }
}
