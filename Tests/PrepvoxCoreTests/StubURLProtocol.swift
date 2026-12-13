import Foundation
import Testing

@Suite(.serialized) struct NetworkTests {}

final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    private nonisolated(unsafe) static var storedHandler: Handler?
    private nonisolated(unsafe) static var storedRequests: [URLRequest] = []
    private nonisolated(unsafe) static var storedFailureAfterData: Error?
    private static let lock = NSLock()

    static var requests: [URLRequest] {
        lock.withLock { storedRequests }
    }

    static func session(failAfterData: Error? = nil, handler: @escaping Handler) -> URLSession {
        lock.withLock {
            storedRequests = []
            storedHandler = handler
            storedFailureAfterData = failAfterData
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var logged = request
        if logged.httpBody == nil, let stream = request.httpBodyStream {
            logged.httpBody = Self.readAll(stream)
        }
        let handler = Self.lock.withLock {
            Self.storedRequests.append(logged)
            return Self.storedHandler
        }
        do {
            guard let handler else { throw URLError(.badServerResponse) }
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            if let failure = Self.lock.withLock({ Self.storedFailureAfterData }) {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) {
                    self.client?.urlProtocol(self, didFailWithError: failure)
                }
            } else {
                client?.urlProtocolDidFinishLoading(self)
            }
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func readAll(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
