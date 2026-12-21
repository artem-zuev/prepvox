import Foundation

public struct PlanGenerator: Sendable {
    private let client: any LLMClient

    public init(client: any LLMClient) {
        self.client = client
    }

    public func makePlan(setup: InterviewSetup, settings: AppSettings) async throws -> InterviewPlan {
        let request = MessageRequest(
            model: settings.backgroundModel.model,
            maxTokens: 16000,
            system: Prompts.interviewer(settings.interviewerPrompt),
            messages: [Message(role: .user, content: Prompts.planInstruction(setup: setup))],
            effort: settings.backgroundModel.effort.rawValue,
            jsonSchema: InterviewPlan.jsonSchema
        )
        return try await client.decode(request)
    }
}
