import Foundation
import Testing
@testable import PrepvoxCore

private struct ScriptedClient: LLMClient {
    let events: [StreamEvent]

    func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        let events = events
        return AsyncThrowingStream { continuation in
            events.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
}

private struct Sample: Decodable, Equatable {
    var a: Int
}

private let request = MessageRequest(model: "m", maxTokens: 10, messages: [Message(role: .user, content: "hi")])

@Test func decodeJoinsDeltas() async throws {
    let client = ScriptedClient(events: [.textDelta(#"{"a":"#), .textDelta("1}"), .stop(reason: "end_turn")])
    let value: Sample = try await client.decode(request)
    #expect(value == Sample(a: 1))
}

@Test func decodeThrowsIncompleteWithoutStop() async {
    let client = ScriptedClient(events: [.textDelta(#"{"a":1}"#)])
    await #expect(throws: LLMError.incomplete) { let _: Sample = try await client.decode(request) }
}

@Test func decodeThrowsOnMaxTokens() async {
    let client = ScriptedClient(events: [.textDelta(#"{"a":"#), .stop(reason: "max_tokens")])
    await #expect(throws: LLMError.decoding("max_tokens")) { let _: Sample = try await client.decode(request) }
}

@Test func decodeThrowsRefusal() async {
    let client = ScriptedClient(events: [.stop(reason: "refusal")])
    await #expect(throws: LLMError.refusal(nil)) { let _: Sample = try await client.decode(request) }
}

@Test func decodeThrowsDecodingWithText() async {
    let client = ScriptedClient(events: [.textDelta("oops"), .stop(reason: "end_turn")])
    await #expect(throws: LLMError.decoding("oops")) { let _: Sample = try await client.decode(request) }
}
