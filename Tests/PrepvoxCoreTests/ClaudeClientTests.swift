import Foundation
import Testing
@testable import PrepvoxCore

private final class SleepRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [Duration] = []
    var durations: [Duration] { lock.withLock { stored } }
    func record(_ duration: Duration) { lock.withLock { stored.append(duration) } }
}

private typealias Reply = (HTTPURLResponse, Data)

private func reply(_ status: Int, _ body: String, url: URL, headers: [String: String] = [:]) -> Reply {
    (HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)!, Data(body.utf8))
}

private let textBody = #"{"content":[{"type":"text","text":"Hi"}],"stop_reason":"end_turn"}"#

private func sse(_ events: [String]) -> String {
    events.map { "event: x\ndata: \($0)\n\n" }.joined()
}

private let helloStream = sse([
    #"{"type":"message_start","message":{}}"#,
    #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hel"}}"#,
    #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"lo"}}"#,
    #"{"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#,
    #"{"type":"message_stop"}"#,
])

private let overloadedLine = #"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#

private func makeRequest(schema: JSONValue? = nil) -> MessageRequest {
    MessageRequest(model: "claude-sonnet-5-5", maxTokens: 100, messages: [Message(role: .user, content: "hi")], jsonSchema: schema)
}

private func bodyJSON(_ request: URLRequest) throws -> [String: Any] {
    let data = try #require(request.httpBody)
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func collect(_ stream: AsyncThrowingStream<StreamEvent, Error>) async -> ([StreamEvent], Error?) {
    var events: [StreamEvent] = []
    do {
        for try await event in stream { events.append(event) }
        return (events, nil)
    } catch {
        return (events, error)
    }
}

extension NetworkTests {
    @Suite struct ClaudeClientTests {
        private func client(_ recorder: SleepRecorder, _ handler: @escaping @Sendable (URLRequest) throws -> Reply) -> ClaudeClient {
            ClaudeClient(apiKey: "sk-test", session: StubURLProtocol.session(handler: handler), sleep: { recorder.record($0) })
        }

        @Test func sendsHeadersAndBody() async throws {
            let recorder = SleepRecorder()
            let client = client(recorder) { reply(200, textBody, url: $0.url!) }
            _ = try await client.send(makeRequest())
            let request = try #require(StubURLProtocol.requests.first)
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval == 600)
            #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "sk-test")
            #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
            #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")
            #expect(request.value(forHTTPHeaderField: "content-type") == "application/json")
            let json = try bodyJSON(request)
            #expect(json["stream"] as? Bool == false)
            #expect(json["model"] as? String == "claude-sonnet-5-5")
        }

        @Test func sendReturnsText() async throws {
            let body = #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"Hi"}],"stop_reason":"end_turn"}"#
            let client = client(SleepRecorder()) { reply(200, body, url: $0.url!) }
            #expect(try await client.send(makeRequest()) == "Hi")
        }

        @Test func sendThrowsRefusal() async {
            let body = #"{"content":[],"stop_reason":"refusal","stop_details":{"category":"cyber"}}"#
            let client = client(SleepRecorder()) { reply(200, body, url: $0.url!) }
            await #expect(throws: ClaudeError.refusal("cyber")) { try await client.send(makeRequest()) }
        }

        @Test func sendThrowsOnMaxTokens() async {
            let body = #"{"content":[{"type":"text","text":"x"}],"stop_reason":"max_tokens"}"#
            let client = client(SleepRecorder()) { reply(200, body, url: $0.url!) }
            await #expect(throws: ClaudeError.decoding("max_tokens")) { try await client.send(makeRequest()) }
        }

        @Test func retriesOn429ThenSucceeds() async throws {
            let recorder = SleepRecorder()
            let client = client(recorder) { request in
                if StubURLProtocol.requests.count == 1 {
                    return reply(429, "slow", url: request.url!, headers: ["retry-after": "3"])
                }
                return reply(200, textBody, url: request.url!)
            }
            #expect(try await client.send(makeRequest()) == "Hi")
            #expect(StubURLProtocol.requests.count == 2)
            #expect(recorder.durations == [.seconds(3)])
        }

        @Test func capsRetryAfterAtTenSeconds() async throws {
            let recorder = SleepRecorder()
            let client = client(recorder) { request in
                if StubURLProtocol.requests.count == 1 {
                    return reply(429, "slow", url: request.url!, headers: ["retry-after": "30"])
                }
                return reply(200, textBody, url: request.url!)
            }
            _ = try await client.send(makeRequest())
            #expect(recorder.durations == [.seconds(10)])
        }

        @Test func givesUpAfterTwoRetries() async {
            let recorder = SleepRecorder()
            let client = client(recorder) { reply(503, "down", url: $0.url!) }
            await #expect(throws: ClaudeError.http(status: 503, body: "down")) { try await client.send(makeRequest()) }
            #expect(StubURLProtocol.requests.count == 3)
            #expect(recorder.durations == [.seconds(1), .seconds(2)])
        }

        @Test func doesNotRetry400() async {
            let recorder = SleepRecorder()
            let client = client(recorder) { reply(400, "bad", url: $0.url!) }
            await #expect(throws: ClaudeError.http(status: 400, body: "bad")) { try await client.send(makeRequest()) }
            #expect(StubURLProtocol.requests.count == 1)
            #expect(recorder.durations.isEmpty)
        }

        @Test func streamYieldsDeltas() async throws {
            let client = client(SleepRecorder()) { reply(200, helloStream, url: $0.url!) }
            let (events, error) = await collect(client.stream(makeRequest()))
            #expect(error == nil)
            #expect(events == [.textDelta("Hel"), .textDelta("lo"), .stop(reason: "end_turn")])
            let request = try #require(StubURLProtocol.requests.first)
            let json = try bodyJSON(request)
            #expect(json["stream"] as? Bool == true)
        }

        @Test func streamRetriesOverloadedBeforeFirstEvent() async {
            let recorder = SleepRecorder()
            let client = client(recorder) { request in
                if StubURLProtocol.requests.count == 1 {
                    return reply(200, sse([overloadedLine]), url: request.url!)
                }
                return reply(200, helloStream, url: request.url!)
            }
            let (events, error) = await collect(client.stream(makeRequest()))
            #expect(error == nil)
            #expect(events == [.textDelta("Hel"), .textDelta("lo"), .stop(reason: "end_turn")])
            #expect(StubURLProtocol.requests.count == 2)
            #expect(recorder.durations == [.seconds(1)])
        }

        @Test func streamDoesNotRetryAfterFirstEvent() async {
            let body = sse([
                #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hel"}}"#,
                overloadedLine,
            ])
            let client = client(SleepRecorder()) { reply(200, body, url: $0.url!) }
            let (events, error) = await collect(client.stream(makeRequest()))
            #expect(events == [.textDelta("Hel")])
            #expect(error as? ClaudeError == .stream("overloaded_error: Overloaded"))
            #expect(StubURLProtocol.requests.count == 1)
        }

        @Test func streamDoesNotRetryNetworkErrorAfterFirstEvent() async {
            let padding = String(repeating: "event: ping\n", count: 3000)
            let body = padding + sse([#"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hel"}}"#])
            let session = StubURLProtocol.session(failAfterData: URLError(.networkConnectionLost)) {
                reply(200, body, url: $0.url!)
            }
            let client = ClaudeClient(apiKey: "k", session: session, sleep: { _ in })
            let (events, error) = await collect(client.stream(makeRequest()))
            #expect(events == [.textDelta("Hel")])
            #expect((error as? URLError)?.code == .networkConnectionLost)
            #expect(StubURLProtocol.requests.count == 1)
        }

        @Test func streamHTTPErrorThrows() async {
            let client = client(SleepRecorder()) { reply(401, "nope", url: $0.url!) }
            let (events, error) = await collect(client.stream(makeRequest()))
            #expect(events.isEmpty)
            #expect(error as? ClaudeError == .http(status: 401, body: "nope"))
            #expect(StubURLProtocol.requests.count == 1)
        }

        @Test func bodyEncodingIsStable() throws {
            let schema: JSONValue = ["type": "object", "properties": ["a": 1, "b": 2, "c": 3, "d": 4], "required": ["a"], "title": "t"]
            let request = makeRequest(schema: schema)
            #expect(try ClaudeClient.body(for: request) == ClaudeClient.body(for: request))
        }
    }
}
