import Foundation
import Testing
@testable import PrepvoxCore

private func reply(_ status: Int, _ body: String, url: URL) -> (HTTPURLResponse, Data) {
    (HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
}

private func sse(_ chunks: [String]) -> String {
    chunks.map { "data: \($0)\n\n" }.joined() + "data: [DONE]\n\n"
}

private func chunk(content: String? = nil, reasoning: String? = nil, finish: String? = nil) -> String {
    var delta: [String: Any] = [:]
    if let content { delta["content"] = content }
    if let reasoning { delta["reasoning"] = reasoning; delta["reasoning_content"] = reasoning }
    let choice: [String: Any] = ["index": 0, "delta": delta, "finish_reason": finish ?? NSNull()]
    let payload: [String: Any] = ["id": "c1", "object": "chat.completion.chunk", "choices": [choice]]
    return String(decoding: try! JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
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

private let request = MessageRequest(
    model: "openai/gpt-oss-20b", maxTokens: 1024, system: "S",
    messages: [Message(role: .user, content: "u"), Message(role: .assistant, content: "a"), Message(role: .user, content: "u2")],
    effort: "low", jsonSchema: ["type": "object"]
)

extension NetworkTests {
    @Suite struct OpenAICompatibleClientTests {
        private func client(key: String? = "sk-or", _ handler: @escaping StubURLProtocol.Handler) -> OpenAICompatibleClient {
            OpenAICompatibleClient(baseURL: URL(string: "http://localhost:1234/v1")!, apiKey: key,
                                   session: StubURLProtocol.session(handler: handler), sleep: { _ in })
        }

        @Test func requestShape() async throws {
            let client = client { reply(200, sse([chunk(content: "Hi", finish: "stop")]), url: $0.url!) }
            _ = await collect(client.stream(request))
            let sent = try #require(StubURLProtocol.requests.first)
            #expect(sent.httpMethod == "POST")
            #expect(sent.url?.absoluteString == "http://localhost:1234/v1/chat/completions")
            #expect(sent.value(forHTTPHeaderField: "Authorization") == "Bearer sk-or")
            #expect(sent.value(forHTTPHeaderField: "Content-Type") == "application/json")
            let body = try #require(sent.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["model"] as? String == "openai/gpt-oss-20b")
            #expect(json["stream"] as? Bool == true)
            #expect(json["max_tokens"] as? Int == 1024)
            #expect(json["max_completion_tokens"] == nil)
            #expect(json["reasoning_effort"] as? String == "low")
            let messages = try #require(json["messages"] as? [[String: String]])
            #expect(messages.map { $0["role"] } == ["system", "user", "assistant", "user"])
            #expect(messages.map { $0["content"] } == ["S", "u", "a", "u2"])
            let format = try #require(json["response_format"] as? [String: Any])
            #expect(format["type"] as? String == "json_schema")
            let schema = try #require(format["json_schema"] as? [String: Any])
            #expect(schema["strict"] as? Bool == true)
            #expect(schema["name"] as? String == "response")
            #expect((schema["schema"] as? [String: Any])?["type"] as? String == "object")
        }

        @Test(arguments: [("gpt-6-luna", "low"), ("o4-mini", "low"), ("gpt-4.1", nil), ("gpt-4o-mini", nil), ("gpt-3.5-turbo", nil)])
        func openAIGetsItsOwnTokenAndEffortFields(model: String, effort: String?) async throws {
            let session = StubURLProtocol.session { reply(200, sse([chunk(finish: "stop")]), url: $0.url!) }
            let client = OpenAICompatibleClient(baseURL: URL(string: "https://api.openai.com/v1")!, apiKey: "k", session: session)
            _ = await collect(client.stream(MessageRequest(model: model, maxTokens: 10, messages: [Message(role: .user, content: "hi")], effort: "low")))
            let body = try #require(StubURLProtocol.requests.first?.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["max_completion_tokens"] as? Int == 10)
            #expect(json["max_tokens"] == nil)
            #expect(json["reasoning_effort"] as? String == effort)
        }

        @Test func omitsOptionalFields() async throws {
            let plain = MessageRequest(model: "m", maxTokens: 10, messages: [Message(role: .user, content: "hi")])
            let client = client(key: nil) { reply(200, sse([chunk(finish: "stop")]), url: $0.url!) }
            _ = await collect(client.stream(plain))
            let sent = try #require(StubURLProtocol.requests.first)
            #expect(sent.value(forHTTPHeaderField: "Authorization") == nil)
            let body = try #require(sent.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["response_format"] == nil)
            #expect(json["reasoning_effort"] == nil)
            #expect((json["messages"] as? [[String: String]])?.map { $0["role"] } == ["user"])
        }

        @Test func streamsContentAndSkipsReasoning() async {
            let body = sse([chunk(reasoning: "thinking…"), chunk(content: "Hel"), chunk(content: "lo"), chunk(finish: "stop")])
            let client = client { reply(200, body, url: $0.url!) }
            let (events, error) = await collect(client.stream(request))
            #expect(error == nil)
            #expect(events == [.textDelta("Hel"), .textDelta("lo"), .stop(reason: "end_turn")])
        }

        @Test func contentAndFinishInOneChunk() async {
            let client = client { reply(200, sse([chunk(content: "Hi", finish: "stop")]), url: $0.url!) }
            let (events, _) = await collect(client.stream(request))
            #expect(events == [.textDelta("Hi"), .stop(reason: "end_turn")])
        }

        @Test func lengthFinishIsAnError() async {
            let client = client { reply(200, sse([chunk(content: #"{"a":"#), chunk(finish: "length")]), url: $0.url!) }
            let (events, _) = await collect(client.stream(request))
            #expect(events.last == .stop(reason: "max_tokens"))
            await #expect(throws: LLMError.decoding("max_tokens")) {
                let _: [String: String] = try await client.decode(request)
            }
        }

        @Test func errorEventThrows() async {
            let body = "data: " + #"{"error":{"message":"Model unloaded","type":"server_error"}}"# + "\n\n"
            let client = client { reply(200, body, url: $0.url!) }
            let (events, error) = await collect(client.stream(request))
            #expect(events.isEmpty)
            #expect(error as? LLMError == .stream("Model unloaded"))
        }

        @Test func retriesServerErrorThenStreams() async {
            let client = client { request in
                if StubURLProtocol.requests.count == 1 { return reply(503, "busy", url: request.url!) }
                return reply(200, sse([chunk(content: "Hi", finish: "stop")]), url: request.url!)
            }
            let (events, error) = await collect(client.stream(request))
            #expect(error == nil)
            #expect(events == [.textDelta("Hi"), .stop(reason: "end_turn")])
            #expect(StubURLProtocol.requests.count == 2)
        }

        @Test func listsModels() async throws {
            let client = client { reply(200, #"{"object":"list","data":[{"id":"qwen3-8b","object":"model"},{"id":"gpt-oss-20b","object":"model"}]}"#, url: $0.url!) }
            #expect(try await client.models() == ["gpt-oss-20b", "qwen3-8b"])
            let sent = try #require(StubURLProtocol.requests.first)
            #expect(sent.url?.absoluteString == "http://localhost:1234/v1/models")
            #expect(sent.value(forHTTPHeaderField: "Authorization") == "Bearer sk-or")
        }

        @Test(arguments: [
            ("https://api.example.com/v1", true), ("http://localhost:1234/v1", true), ("http://127.0.0.1:1234", true),
            ("http://[::1]:1234", true), ("http://api.example.com/v1", false), ("http://192.168.1.5:1234", false),
        ])
        func keyIsSentOnlyOverHTTPSOrToThisMac(address: String, sent: Bool) async throws {
            let session = StubURLProtocol.session { reply(200, #"{"data":[]}"#, url: $0.url!) }
            _ = try await OpenAICompatibleClient(baseURL: URL(string: address)!, apiKey: "k", session: session).models()
            let request = try #require(StubURLProtocol.requests.first)
            #expect((request.value(forHTTPHeaderField: "Authorization") != nil) == sent)
        }

        @Test func keyAccountBelongsToOneServer() throws {
            func account(_ address: String) -> String? { URL(string: address).flatMap(OpenAICompatibleClient.keyAccount(for:)) }
            #expect(account("https://api.example.com/v1") == "openai-compatible:api.example.com")
            #expect(account("https://API.example.com/other") == account("https://api.example.com/v1"))
            #expect(account("http://localhost:1234/v1") == "openai-compatible:localhost:1234")
            #expect(account("http://localhost:8080/v1") != account("http://localhost:1234/v1"))
            #expect(account("https://api.example.co/v1") != account("https://api.example.com/v1"))
            #expect(account("not an address") == nil)
        }

        @Test func modelsHTTPErrorThrows() async {
            let client = client { reply(401, "nope", url: $0.url!) }
            await #expect(throws: LLMError.http(status: 401, body: "nope")) { _ = try await client.models() }
        }
    }
}
