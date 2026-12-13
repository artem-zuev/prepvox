import Foundation

public struct PlanGenerator: Sendable {
    private let client: ClaudeClient

    public init(client: ClaudeClient) {
        self.client = client
    }

    public func makePlan(setup: InterviewSetup, settings: AppSettings) async throws -> InterviewPlan {
        let request = MessageRequest(
            model: settings.planModel,
            maxTokens: 16000,
            system: Prompts.interviewer(settings.interviewerPrompt),
            messages: [Message(role: .user, content: Prompts.planInstruction(setup: setup))],
            effort: "high",
            jsonSchema: InterviewPlan.jsonSchema
        )
        let text = try await client.send(request)
        guard let plan = try? JSONDecoder().decode(InterviewPlan.self, from: Data(text.utf8)) else {
            throw ClaudeError.decoding(text)
        }
        return plan
    }
}
