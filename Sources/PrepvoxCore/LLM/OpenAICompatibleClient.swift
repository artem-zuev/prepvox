import Foundation

public struct OpenAICompatibleClient: LLMClient {
    private let baseURL: URL
    private let apiKey: String?
    private let streamer: HTTPStreamer

    public init(baseURL: URL, apiKey: String? = nil, session: URLSession = .uncached,
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        streamer = HTTPStreamer(session: session, sleep: sleep)
    }

    public func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        streamer.events({
            var urlRequest = authorized(baseURL.appendingPathComponent("chat/completions"))
            urlRequest.httpMethod = "POST"
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            urlRequest.httpBody = try JSONEncoder().encode(Body(request, isOpenAI: baseURL.host()?.lowercased() == "api.openai.com"))
            return urlRequest
        }, parse: Self.events(fromLine:))
    }

    public func models() async throws -> [String] {
        struct List: Decodable {
            struct Model: Decodable { var id: String }
            var data: [Model]
        }
        let data = try await streamer.data(for: authorized(baseURL.appendingPathComponent("models")))
        return try JSONDecoder().decode(List.self, from: data).data.map(\.id).sorted()
    }

    public static func keyAccount(for url: URL) -> String? {
        guard let host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        return "openai-compatible:\(host)" + (url.port.map { ":\($0)" } ?? "")
    }

    public static func acceptsKey(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" || ["localhost", "127.0.0.1", "::1"].contains(url.host()?.lowercased())
    }

    private func authorized(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        if let apiKey, !apiKey.isEmpty, Self.acceptsKey(url) { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private static func events(fromLine line: String) throws -> [StreamEvent] {
        guard line.hasPrefix("data:") else { return [] }
        let json = line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
        guard json != "[DONE]" else { return [] }
        guard let chunk = try? JSONDecoder().decode(Chunk.self, from: Data(json.utf8)) else {
            throw LLMError.decoding(line)
        }
        if let error = chunk.error { throw LLMError.stream(error.message ?? json) }
        var events: [StreamEvent] = []
        for choice in chunk.choices ?? [] {
            if let content = choice.delta?.content, !content.isEmpty { events.append(.textDelta(content)) }
            if let finish = choice.finishReason { events.append(.stop(reason: stopReason(finish))) }
        }
        return events
    }

    private static func stopReason(_ finish: String) -> String {
        switch finish {
        case "stop": "end_turn"
        case "length": "max_tokens"
        case "content_filter": "refusal"
        default: finish
        }
    }

    private struct Chunk: Decodable {
        var choices: [Choice]?
        var error: APIError?

        struct Choice: Decodable {
            var delta: Delta?
            var finishReason: String?

            enum CodingKeys: String, CodingKey {
                case delta
                case finishReason = "finish_reason"
            }
        }

        struct Delta: Decodable {
            var content: String?
        }

        struct APIError: Decodable {
            var message: String?
        }
    }

    private struct Body: Encodable {
        var model: String
        var messages: [Message]
        var stream = true
        var maxTokens: Int?
        var maxCompletionTokens: Int?
        var reasoningEffort: String?
        var responseFormat: ResponseFormat?

        init(_ request: MessageRequest, isOpenAI: Bool) {
            model = request.model
            messages = (request.system.map { [Message(role: "system", content: $0)] } ?? [])
                + request.messages.map { Message(role: $0.role.rawValue, content: $0.content) }
            maxTokens = isOpenAI ? nil : request.maxTokens
            maxCompletionTokens = isOpenAI ? request.maxTokens : nil
            let rejectsEffort = isOpenAI && ["gpt-3.5", "gpt-4"].contains { request.model.hasPrefix($0) }
            reasoningEffort = rejectsEffort ? nil : request.effort
            responseFormat = request.jsonSchema.map { ResponseFormat(jsonSchema: .init(schema: $0)) }
        }

        enum CodingKeys: String, CodingKey {
            case model, messages, stream
            case maxTokens = "max_tokens"
            case maxCompletionTokens = "max_completion_tokens"
            case reasoningEffort = "reasoning_effort"
            case responseFormat = "response_format"
        }

        struct Message: Encodable {
            var role: String
            var content: String
        }

        struct ResponseFormat: Encodable {
            var type = "json_schema"
            var jsonSchema: Schema

            enum CodingKeys: String, CodingKey {
                case type
                case jsonSchema = "json_schema"
            }

            struct Schema: Encodable {
                var name = "response"
                var strict = true
                var schema: JSONValue
            }
        }
    }
}
