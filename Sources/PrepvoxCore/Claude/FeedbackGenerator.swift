import Foundation

public struct FeedbackGenerator: Sendable {
    private let client: ClaudeClient

    public init(client: ClaudeClient) {
        self.client = client
    }

    public func makeReport(interview: Interview, settings: AppSettings) async throws -> FeedbackReport {
        let metrics = FluencyMetrics.compute(turns: interview.turns)
        let request = MessageRequest(
            model: settings.planModel,
            maxTokens: 32000,
            system: Prompts.feedbackSystem,
            messages: [Message(role: .user, content: Prompts.feedbackInstruction(interview: interview, metrics: metrics))],
            effort: "high",
            jsonSchema: FeedbackReport.jsonSchema
        )
        var text = ""
        for try await event in client.stream(request) {
            switch event {
            case .textDelta(let delta): text += delta
            case .stop(let reason): if reason == "refusal" { throw ClaudeError.refusal(nil) }
            }
        }
        guard var report = try? JSONDecoder().decode(FeedbackReport.self, from: Data(text.utf8)) else {
            throw ClaudeError.decoding(text)
        }
        let candidateIds = Set(interview.turns.filter { $0.speaker == .candidate }.map(\.id))
        report.items = report.items.filter { candidateIds.contains($0.turnId) }
        return report
    }
}
