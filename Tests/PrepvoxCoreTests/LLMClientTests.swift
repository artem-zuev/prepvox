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

@Suite struct LLMClientTests {
    @Test func decodeJoinsDeltas() async throws {
        let client = ScriptedClient(events: [.textDelta(#"{"a":"#), .textDelta("1}"), .stop(.finished)])
        let value: Sample = try await client.decode(request)
        #expect(value == Sample(a: 1))
    }

    @Test func decodeThrowsIncompleteWithoutStop() async {
        let client = ScriptedClient(events: [.textDelta(#"{"a":1}"#)])
        await #expect(throws: LLMError.incomplete) { let _: Sample = try await client.decode(request) }
    }

    @Test func decodeThrowsOnMaxTokens() async {
        let client = ScriptedClient(events: [.textDelta(#"{"a":"#), .stop(.truncated)])
        await #expect(throws: LLMError.truncated) { let _: Sample = try await client.decode(request) }
    }

    @Test func decodeThrowsRefusal() async {
        let client = ScriptedClient(events: [.stop(.refused)])
        await #expect(throws: LLMError.refusal) { let _: Sample = try await client.decode(request) }
    }

    @Test func decodeThrowsDecodingWithText() async {
        let client = ScriptedClient(events: [.textDelta("oops"), .stop(.finished)])
        await #expect(throws: LLMError.decoding("oops")) { let _: Sample = try await client.decode(request) }
    }
}
