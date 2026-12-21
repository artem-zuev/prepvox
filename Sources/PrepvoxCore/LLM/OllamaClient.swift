import Foundation

public struct OllamaClient: LLMClient {
    private let baseURL: URL
    private let contextLength: Int
    private let streamer: HTTPStreamer

    public init(baseURL: URL, contextLength: Int, session: URLSession = .uncached,
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.baseURL = baseURL
        self.contextLength = contextLength
        streamer = HTTPStreamer(session: session, sleep: sleep)
    }

    public func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        let body = Body(request, contextLength: contextLength)
        return streamer.events({
            var urlRequest = URLRequest(url: baseURL.appendingPathComponent("api/chat"))
            urlRequest.httpMethod = "POST"
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            urlRequest.httpBody = try JSONEncoder().encode(body)
            return urlRequest
        }, parse: Self.events(fromLine:))
    }

    public func models() async throws -> [String] {
        struct Tags: Decodable {
            struct Model: Decodable { var name: String }
            var models: [Model]
        }
        let data = try await streamer.data(for: URLRequest(url: baseURL.appendingPathComponent("api/tags")))
        return try JSONDecoder().decode(Tags.self, from: data).models.map(\.name).sorted()
    }

    private static func events(fromLine line: String) throws -> [StreamEvent] {
        guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        guard let chunk = try? JSONDecoder().decode(Chunk.self, from: Data(line.utf8)) else {
            throw LLMError.decoding(line)
        }
        if let error = chunk.error { throw LLMError.stream(error) }
        var events: [StreamEvent] = []
        if let content = chunk.message?.content, !content.isEmpty { events.append(.textDelta(content)) }
        if chunk.done == true { events.append(.stop(reason: chunk.doneReason == "length" ? "max_tokens" : "end_turn")) }
        return events
    }

    private struct Chunk: Decodable {
        var message: ChunkMessage?
        var done: Bool?
        var doneReason: String?
        var error: String?

        struct ChunkMessage: Decodable {
            var content: String?
        }

        enum CodingKeys: String, CodingKey {
            case message, done, error
            case doneReason = "done_reason"
        }
    }

    private struct Body: Encodable, Sendable {
        var model: String
        var messages: [Message]
        var stream = true
        var think: Bool?
        var truncate = false
        var format: JSONValue?
        var options: Options

        init(_ request: MessageRequest, contextLength: Int) {
            model = request.model
            messages = (request.system.map { [Message(role: "system", content: $0)] } ?? [])
                + request.messages.map { Message(role: $0.role.rawValue, content: $0.content) }
            think = switch request.effort {
            case "low": false
            case "high": true
            default: nil
            }
            format = request.jsonSchema
            options = Options(numCtx: contextLength, numPredict: request.maxTokens)
        }

        struct Message: Encodable, Sendable {
            var role: String
            var content: String
        }

        struct Options: Encodable, Sendable {
            var numCtx: Int
            var numPredict: Int

            enum CodingKeys: String, CodingKey {
                case numCtx = "num_ctx"
                case numPredict = "num_predict"
            }
        }
    }
}
