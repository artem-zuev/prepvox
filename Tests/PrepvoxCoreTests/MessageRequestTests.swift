import Foundation
import Testing
@testable import PrepvoxCore

private func encoded(_ request: MessageRequest) throws -> [String: Any] {
    let data = try JSONEncoder().encode(request)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}

@Test func encodesInterviewRequest() throws {
    let request = MessageRequest(
        model: "claude-sonnet-5-5",
        maxTokens: 1024,
        system: "S",
        messages: [
            Message(role: .user, content: "u"),
            Message(role: .assistant, content: "a"),
            Message(role: .system, content: "s"),
        ],
        effort: "low",
        thinkingBetweenTools: true,
        stream: true
    )
    let json = try encoded(request)
    #expect((json["thinking"] as? [String: Any])?["type"] as? String == "between_tools")
    let outputConfig = try #require(json["output_config"] as? [String: Any])
    #expect(outputConfig["effort"] as? String == "low")
    #expect(outputConfig["format"] == nil)
    #expect((json["cache_control"] as? [String: Any])?["type"] as? String == "ephemeral")
    #expect(json["fallbacks"] as? String == "default")
    #expect(json["stream"] as? Bool == true)
    #expect(json["max_tokens"] as? Int == 1024)
    #expect(json["system"] as? String == "S")
    #expect(json["model"] as? String == "claude-sonnet-5-5")
    #expect((json["messages"] as? [[String: Any]])?.count == 3)
}

@Test func encodesPlanRequest() throws {
    let request = MessageRequest(
        model: "claude-opus-5-5",
        maxTokens: 4096,
        messages: [Message(role: .user, content: "plan")],
        effort: "high",
        jsonSchema: ["type": "object"]
    )
    let json = try encoded(request)
    let format = try #require((json["output_config"] as? [String: Any])?["format"] as? [String: Any])
    #expect(format["type"] as? String == "json_schema")
    #expect((format["schema"] as? [String: Any])?["type"] as? String == "object")
    #expect(json["thinking"] == nil)
    #expect(json["stream"] as? Bool == false)
}

@Test func encodesSystemMessageInHistory() throws {
    let request = MessageRequest(
        model: "claude-sonnet-5-5",
        maxTokens: 10,
        messages: [Message(role: .system, content: "note")]
    )
    let messages = try #require(try encoded(request)["messages"] as? [[String: String]])
    #expect(messages == [["role": "system", "content": "note"]])
}

@Test func omitsOptionalKeys() throws {
    let request = MessageRequest(
        model: "claude-sonnet-5-5",
        maxTokens: 10,
        messages: [Message(role: .user, content: "hi")]
    )
    let json = try encoded(request)
    #expect(json["system"] == nil)
    #expect(json["output_config"] == nil)
    #expect(json["thinking"] == nil)
}

@Test func haikuHasNoFallbacks() throws {
    let request = MessageRequest(
        model: "claude-haiku-5-5",
        maxTokens: 10,
        messages: [Message(role: .user, content: "hi")]
    )
    #expect(try encoded(request)["fallbacks"] == nil)
}
