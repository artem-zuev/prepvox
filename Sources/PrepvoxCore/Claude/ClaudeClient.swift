import Foundation

public struct ClaudeClient: LLMClient {
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    private let apiKey: String
    private let streamer: HTTPStreamer

    public init(apiKey: String, session: URLSession = .uncached,
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.apiKey = apiKey
        streamer = HTTPStreamer(session: session, sleep: sleep)
    }

    static func body(for request: MessageRequest, stream: Bool) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(Body(request: request, stream: stream))
    }

    public func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        streamer.events({ try makeURLRequest(request) }) { line in
            try SSEParser.event(fromLine: line).map { [$0] } ?? []
        }
    }

    private func makeURLRequest(_ request: MessageRequest) throws -> URLRequest {
        var urlRequest = URLRequest(url: Self.endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        urlRequest.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        urlRequest.setValue("application/json", forHTTPHeaderField: "content-type")
        urlRequest.httpBody = try Self.body(for: request, stream: true)
        return urlRequest
    }

    private struct Body: Encodable {
        var request: MessageRequest
        var stream: Bool

        private enum CodingKeys: String, CodingKey {
            case model, system, messages, thinking, fallbacks, stream
            case maxTokens = "max_tokens"
            case outputConfig = "output_config"
            case cacheControl = "cache_control"
        }

        private struct OutputConfig: Encodable {
            var effort: String?
            var format: Format?

            struct Format: Encodable {
                var type = "json_schema"
                var schema: JSONValue
            }
        }

        private struct TypeTag: Encodable {
            var type: String
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(request.model, forKey: .model)
            try container.encode(request.maxTokens, forKey: .maxTokens)
            try container.encodeIfPresent(request.system, forKey: .system)
            try container.encode(request.messages, forKey: .messages)
            if request.effort != nil || request.jsonSchema != nil {
                let config = OutputConfig(effort: request.effort, format: request.jsonSchema.map { OutputConfig.Format(schema: $0) })
                try container.encode(config, forKey: .outputConfig)
            }
            if request.thinkingBetweenTools && request.model.hasPrefix("claude-sonnet-5-5") {
                try container.encode(TypeTag(type: "between_tools"), forKey: .thinking)
            }
            try container.encode(TypeTag(type: "ephemeral"), forKey: .cacheControl)
            if !request.model.hasPrefix("claude-haiku") {
                try container.encode("default", forKey: .fallbacks)
            }
            try container.encode(stream, forKey: .stream)
        }
    }
}
