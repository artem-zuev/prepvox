import Foundation
import Testing
@testable import PrepvoxCore

private func reply(_ status: Int, _ body: String, url: URL) -> (HTTPURLResponse, Data) {
    (HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
}

private func line(content: String = "", thinking: String? = nil, done: Bool = false, reason: String? = nil) -> String {
    var message: [String: Any] = ["role": "assistant", "content": content]
    if let thinking { message["thinking"] = thinking }
    var payload: [String: Any] = ["model": "qwen3", "message": message, "done": done]
    if let reason { payload["done_reason"] = reason }
    return String(decoding: try! JSONSerialization.data(withJSONObject: payload), as: UTF8.self) + "\n"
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

private func request(effort: String?, schema: JSONValue? = nil) -> MessageRequest {
    MessageRequest(model: "qwen3", maxTokens: 1024, system: "S",
                   messages: [Message(role: .user, content: "u"), Message(role: .assistant, content: "a"), Message(role: .user, content: "u2")],
                   effort: effort, jsonSchema: schema)
}

extension NetworkTests {
    @Suite struct OllamaClientTests {
        private func client(_ handler: @escaping StubURLProtocol.Handler) -> OllamaClient {
            OllamaClient(baseURL: URL(string: "http://localhost:11434")!, contextLength: 32768,
                         session: StubURLProtocol.session(handler: handler), sleep: { _ in })
        }

        private func sentJSON() throws -> [String: Any] {
            let sent = try #require(StubURLProtocol.requests.last)
            let body = try #require(sent.httpBody)
            return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        }

        @Test func requestShape() async throws {
            let client = client { reply(200, line(content: "{}", done: true, reason: "stop"), url: $0.url!) }
            _ = await collect(client.stream(request(effort: "high", schema: ["type": "object"])))
            let sent = try #require(StubURLProtocol.requests.first)
            #expect(sent.httpMethod == "POST")
            #expect(sent.url?.absoluteString == "http://localhost:11434/api/chat")
            let json = try sentJSON()
            #expect(json["model"] as? String == "qwen3")
            #expect(json["stream"] as? Bool == true)
            #expect(json["truncate"] as? Bool == false)
            #expect(json["think"] as? Bool == true)
            #expect((json["format"] as? [String: Any])?["type"] as? String == "object")
            let options = try #require(json["options"] as? [String: Any])
            #expect(options["num_ctx"] as? Int == 32768)
            #expect(options["num_predict"] as? Int == 1024)
            let messages = try #require(json["messages"] as? [[String: String]])
            #expect(messages.map { $0["role"] } == ["system", "user", "assistant", "user"])
            #expect(messages.map { $0["content"] } == ["S", "u", "a", "u2"])
        }

        @Test func thinkFollowsEffort() async throws {
            let client = client { reply(200, line(done: true, reason: "stop"), url: $0.url!) }
            _ = await collect(client.stream(request(effort: "low")))
            #expect(try sentJSON()["think"] as? Bool == false)
            _ = await collect(client.stream(request(effort: "medium")))
            #expect(try sentJSON()["think"] == nil)
            #expect(try sentJSON()["format"] == nil)
        }

        @Test func streamsContentAndSkipsThinking() async {
            let body = line(thinking: "hmm") + line(content: "Hel") + line(content: "lo") + line(done: true, reason: "stop")
            let client = client { reply(200, body, url: $0.url!) }
            let (events, error) = await collect(client.stream(request(effort: "low")))
            #expect(error == nil)
            #expect(events == [.textDelta("Hel"), .textDelta("lo"), .stop(reason: "end_turn")])
        }

        @Test func lengthDoneReasonIsMaxTokens() async {
            let client = client { reply(200, line(content: "{") + line(done: true, reason: "length"), url: $0.url!) }
            let (events, _) = await collect(client.stream(request(effort: "low")))
            #expect(events == [.textDelta("{"), .stop(reason: "max_tokens")])
        }

        @Test func errorLineThrows() async {
            let client = client { reply(200, line(content: "Hi") + #"{"error":"model runner has unexpectedly stopped"}"# + "\n", url: $0.url!) }
            let (events, error) = await collect(client.stream(request(effort: "low")))
            #expect(events == [.textDelta("Hi")])
            #expect(error as? LLMError == .stream("model runner has unexpectedly stopped"))
        }

        @Test func httpErrorThrows() async {
            let body = #"{"error":"the input length exceeds the context length"}"#
            let client = client { reply(400, body, url: $0.url!) }
            let (_, error) = await collect(client.stream(request(effort: "low")))
            #expect(error as? LLMError == .http(status: 400, body: body))
        }

        @Test func listsModels() async throws {
            let client = client { reply(200, #"{"models":[{"name":"qwen3:8b","model":"qwen3:8b"},{"name":"gemma3:12b","model":"gemma3:12b"}]}"#, url: $0.url!) }
            #expect(try await client.models() == ["gemma3:12b", "qwen3:8b"])
            #expect(StubURLProtocol.requests.first?.url?.absoluteString == "http://localhost:11434/api/tags")
        }
    }
}
