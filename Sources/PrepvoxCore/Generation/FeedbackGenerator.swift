import Foundation

public struct FeedbackGenerator: Sendable {
    private let client: any LLMClient

    public init(client: any LLMClient) {
        self.client = client
    }

    public func makeReport(interview: Interview, settings: AppSettings) async throws -> FeedbackReport {
        let metrics = FluencyMetrics.compute(turns: interview.turns, language: interview.setup.interviewLanguage)
        let request = MessageRequest(
            model: settings.backgroundModel.model,
            maxTokens: 32000,
            system: Prompts.feedbackSystem,
            messages: [Message(role: .user, content: Prompts.feedbackInstruction(interview: interview, metrics: metrics))],
            effort: settings.backgroundModel.effort.rawValue,
            jsonSchema: interview.setup.isInNativeLanguage ? FeedbackReport.nativeLanguageSchema : FeedbackReport.jsonSchema
        )
        var report: FeedbackReport = try await client.decode(request)
        let candidateIds = Set(interview.turns.filter { $0.speaker == .candidate }.map(\.id))
        report.items = report.items.filter { candidateIds.contains($0.turnId) }
        report.answers = report.answers?.filter { candidateIds.contains($0.turnId) }
        return report
    }
}
