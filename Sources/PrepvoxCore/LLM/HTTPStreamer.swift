import Foundation

struct HTTPStreamer: Sendable {
    private static let maxRetries = 2

    let session: URLSession
    let sleep: @Sendable (Duration) async throws -> Void

    private struct HTTPFailure: Error {
        var error: LLMError
        var retryAfter: Double?
    }

    func events(_ makeRequest: @escaping @Sendable () throws -> URLRequest,
                parse: @escaping @Sendable (String) throws -> [StreamEvent]) -> AsyncThrowingStream<StreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let urlRequest = try makeRequest()
                    var yielded = false
                    try await retrying(canRetry: { !yielded }) {
                        let (bytes, response) = try await session.bytes(for: urlRequest)
                        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                            var body = Data()
                            for try await byte in bytes { body.append(byte) }
                            try Self.check(response, body: body)
                        }
                        for try await line in bytes.lines {
                            for event in try parse(line) {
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

    func data(for request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw LLMError.http(status: http.statusCode, body: String(decoding: data, as: UTF8.self))
        }
        return data
    }

    private static func check(_ response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return }
        let retryAfter = http.value(forHTTPHeaderField: "retry-after").flatMap(Double.init)
        throw HTTPFailure(
            error: .http(status: http.statusCode, body: String(decoding: body, as: UTF8.self)),
            retryAfter: retryAfter)
    }

    private func retrying<T>(canRetry: () -> Bool = { true },
                             _ operation: () async throws -> T) async throws -> T {
        var attempt = 0
        while true {
            do {
                return try await operation()
            } catch {
                let failure = error as? HTTPFailure
                let underlying = failure?.error ?? error
                guard attempt < Self.maxRetries, !Task.isCancelled, canRetry(),
                      Self.isRetryable(underlying) else {
                    throw underlying
                }
                let delay = failure?.retryAfter.map { min($0, 10) } ?? Double(attempt + 1)
                try await sleep(.seconds(delay))
                attempt += 1
            }
        }
    }

    private static func isRetryable(_ error: Error) -> Bool {
        switch error {
        case let LLMError.http(status, _):
            return status == 429 || (500...599).contains(status)
        case let LLMError.stream(message):
            return (message.hasPrefix("overloaded_error") || message.hasPrefix("api_error"))
        case let urlError as URLError:
            return urlError.code != .cancelled
        default:
            return false
        }
    }
}
