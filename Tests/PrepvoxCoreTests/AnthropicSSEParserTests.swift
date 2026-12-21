import Testing
@testable import PrepvoxCore

@Suite struct AnthropicSSEParserTests {
    @Test func parsesTextDelta() throws {
        let line = #"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hello"}}"#
        #expect(try AnthropicSSEParser.event(fromLine: line) == .textDelta("Hello"))
    }

    @Test func parsesTextDeltaWithoutSpace() throws {
        let line = #"data:{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"x"}}"#
        #expect(try AnthropicSSEParser.event(fromLine: line) == .textDelta("x"))
    }

    @Test func parsesStopReason() throws {
        let end = #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn","stop_sequence":null},"usage":{"output_tokens":15}}"#
        let refusal = #"data: {"type":"message_delta","delta":{"stop_reason":"refusal"}}"#
        #expect(try AnthropicSSEParser.event(fromLine: end) == .stop(.finished))
        #expect(try AnthropicSSEParser.event(fromLine: refusal) == .stop(.refused))
    }

    @Test func ignoresNonContentLines() throws {
        let lines = [
            "event: ping",
            #"data: {"type":"ping"}"#,
            #"data: {"type":"message_start","message":{"id":"msg_1","type":"message"}}"#,
            #"data: {"type":"message_stop"}"#,
            #"data: {"type":"message_delta","delta":{"stop_reason":null},"usage":{"output_tokens":3}}"#,
            #"data: {"type":"content_block_start","index":1,"content_block":{"type":"fallback"}}"#,
            #"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":""}}"#,
        ]
        for line in lines {
            #expect(try AnthropicSSEParser.event(fromLine: line) == nil)
        }
    }

    @Test func throwsOnErrorEvent() {
        let line = #"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#
        #expect(throws: LLMError.stream("overloaded_error: Overloaded")) { try AnthropicSSEParser.event(fromLine: line) }
    }

    @Test func throwsOnInvalidJSON() {
        #expect(throws: LLMError.decoding("data: {oops")) { try AnthropicSSEParser.event(fromLine: "data: {oops") }
    }

    @Test func errorEventWithoutMessageStaysStreamError() {
        let line = #"data: {"type":"error","error":{"type":"api_error"}}"#
        #expect(throws: LLMError.stream("api_error: ")) { try AnthropicSSEParser.event(fromLine: line) }
    }
}
