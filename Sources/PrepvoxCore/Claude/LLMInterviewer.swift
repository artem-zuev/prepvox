import Foundation

public struct LLMInterviewer: InterviewerLLM {
    private let client: any LLMClient
    private let model: ModelChoice
    private let system: String

    public init(client: any LLMClient, model: ModelChoice, system: String) {
        self.client = client
        self.model = model
        self.system = system
    }

    public func reply(to history: [Message]) -> AsyncThrowingStream<String, Error> {
        let request = MessageRequest(
            model: model.model, maxTokens: 8192, system: system, messages: history,
            effort: model.effort.rawValue, thinkingBetweenTools: true
        )
        let events = client.stream(request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in events {
                        switch event {
                        case .textDelta(let text):
                            continuation.yield(text)
                        case .stop(let reason):
                            if reason == "refusal" { throw LLMError.refusal(nil) }
                            if reason == "max_tokens" { throw LLMError.decoding("max_tokens") }
                            continuation.finish()
                            return
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
