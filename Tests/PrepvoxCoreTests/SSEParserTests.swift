import Testing
@testable import PrepvoxCore

@Test func parsesTextDelta() throws {
    let line = #"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hello"}}"#
    #expect(try SSEParser.event(fromLine: line) == .textDelta("Hello"))
}

@Test func parsesTextDeltaWithoutSpace() throws {
    let line = #"data:{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"x"}}"#
    #expect(try SSEParser.event(fromLine: line) == .textDelta("x"))
}

@Test func parsesStopReason() throws {
    let end = #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn","stop_sequence":null},"usage":{"output_tokens":15}}"#
    let refusal = #"data: {"type":"message_delta","delta":{"stop_reason":"refusal"}}"#
    #expect(try SSEParser.event(fromLine: end) == .stop(reason: "end_turn"))
    #expect(try SSEParser.event(fromLine: refusal) == .stop(reason: "refusal"))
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
        #expect(try SSEParser.event(fromLine: line) == nil)
    }
}

@Test func throwsOnErrorEvent() {
    let line = #"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#
    #expect(throws: ClaudeError.stream("overloaded_error: Overloaded")) { try SSEParser.event(fromLine: line) }
}

@Test func throwsOnInvalidJSON() {
    #expect(throws: ClaudeError.decoding("data: {oops")) { try SSEParser.event(fromLine: "data: {oops") }
}

@Test func errorEventWithoutMessageStaysStreamError() {
    let line = #"data: {"type":"error","error":{"type":"api_error"}}"#
    #expect(throws: ClaudeError.stream("api_error: ")) { try SSEParser.event(fromLine: line) }
}
