import Foundation

public struct ClaudeInterviewer: InterviewerLLM {
    private let client: ClaudeClient
    private let model: String
    private let system: String

    public init(client: ClaudeClient, model: String, system: String) {
        self.client = client
        self.model = model
        self.system = system
    }

    public func reply(to history: [Message]) -> AsyncThrowingStream<String, Error> {
        let request = MessageRequest(
            model: model, maxTokens: 1024, system: system, messages: history,
            effort: "low", thinkingBetweenTools: true, stream: true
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
                            if reason == "refusal" { throw ClaudeError.refusal(nil) }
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
