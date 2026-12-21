import Foundation

public enum StreamEvent: Equatable, Sendable {
    case textDelta(String)
    case stop(reason: String?)
}

public enum LLMError: Error, Equatable {
    case http(status: Int, body: String)
    case stream(String)
    case refusal(String?)
    case decoding(String)
    case incomplete
    case cliNotFound(String)
    case notSignedIn(String)
    case rateLimited(String)
}

public protocol LLMClient: Sendable {
    func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error>
}

extension LLMClient {
    func decode<T: Decodable>(_ request: MessageRequest) async throws -> T {
        var text = ""
        var finished = false
        for try await event in stream(request) {
            switch event {
            case .textDelta(let delta):
                text += delta
            case .stop(let reason):
                if reason == "refusal" { throw LLMError.refusal(nil) }
                if reason == "max_tokens" { throw LLMError.decoding("max_tokens") }
                finished = true
            }
        }
        guard finished else { throw LLMError.incomplete }
        guard let value = try? JSONDecoder().decode(T.self, from: Data(text.utf8)) else {
            throw LLMError.decoding(text)
        }
        return value
    }
}
