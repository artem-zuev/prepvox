import Foundation

public struct ClaudeClient: Sendable {
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private static let maxRetries = 2

    private let apiKey: String
    private let session: URLSession
    private let sleep: @Sendable (Duration) async throws -> Void

    public init(apiKey: String, session: URLSession = .shared,
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.apiKey = apiKey
        self.session = session
        self.sleep = sleep
    }

    private struct HTTPFailure: Error {
        var error: ClaudeError
        var retryAfter: Double?
    }

    private struct Response: Decodable {
        var content: [Block]
        var stopReason: String?
        var stopDetails: StopDetails?

        struct Block: Decodable {
            var type: String
            var text: String?

            enum CodingKeys: String, CodingKey { case type, text }
        }

        struct StopDetails: Decodable {
            var category: String?

            enum CodingKeys: String, CodingKey { case category }
        }

        enum CodingKeys: String, CodingKey {
            case content
            case stopReason = "stop_reason"
            case stopDetails = "stop_details"
        }
    }

    static func body(for request: MessageRequest) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(request)
    }

    public func send(_ request: MessageRequest) async throws -> String {
        var request = request
        request.stream = false
        let urlRequest = try makeURLRequest(request)
        let data = try await retrying {
            let (data, response) = try await session.data(for: urlRequest)
            try Self.check(response, body: data)
            return data
        }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw ClaudeError.decoding(String(decoding: data, as: UTF8.self))
        }
        switch decoded.stopReason {
        case "refusal": throw ClaudeError.refusal(decoded.stopDetails?.category)
        case "max_tokens": throw ClaudeError.decoding("max_tokens")
        default: break
        }
        return decoded.content.filter { $0.type == "text" }.compactMap(\.text).joined()
    }

    public func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        var request = request
        request.stream = true
        let streamRequest = request
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let urlRequest = try makeURLRequest(streamRequest)
                    var yielded = false
                    try await retrying(retryStreamErrors: { !yielded }) {
                        let (bytes, response) = try await session.bytes(for: urlRequest)
                        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                            var body = Data()
                            for try await byte in bytes { body.append(byte) }
                            try Self.check(response, body: body)
                        }
                        for try await line in bytes.lines {
                            if let event = try SSEParser.event(fromLine: line) {
                                yielded = true
                                continuation.yield(event)
                            }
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

    private func makeURLRequest(_ request: MessageRequest) throws -> URLRequest {
        var urlRequest = URLRequest(url: Self.endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        urlRequest.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        urlRequest.setValue("application/json", forHTTPHeaderField: "content-type")
        urlRequest.httpBody = try Self.body(for: request)
        return urlRequest
    }

    private static func check(_ response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return }
        let retryAfter = http.value(forHTTPHeaderField: "retry-after").flatMap(Double.init)
        throw HTTPFailure(
            error: .http(status: http.statusCode, body: String(decoding: body, as: UTF8.self)),
            retryAfter: retryAfter)
    }

    private func retrying<T>(retryStreamErrors: () -> Bool = { false },
                             _ operation: () async throws -> T) async throws -> T {
        var attempt = 0
        while true {
            do {
                return try await operation()
            } catch {
                let failure = error as? HTTPFailure
                let underlying = failure?.error ?? error
                guard attempt < Self.maxRetries, !Task.isCancelled,
                      Self.isRetryable(underlying, retryStreamErrors: retryStreamErrors()) else {
                    throw underlying
                }
                let delay = failure?.retryAfter ?? Double(attempt + 1)
                try await sleep(.seconds(delay))
                attempt += 1
            }
        }
    }

    private static func isRetryable(_ error: Error, retryStreamErrors: Bool) -> Bool {
        switch error {
        case let ClaudeError.http(status, _):
            return status == 429 || (500...599).contains(status)
        case let ClaudeError.stream(message):
            return retryStreamErrors && (message.hasPrefix("overloaded_error") || message.hasPrefix("api_error"))
        case let urlError as URLError:
            return urlError.code != .cancelled
        default:
            return false
        }
    }
}
