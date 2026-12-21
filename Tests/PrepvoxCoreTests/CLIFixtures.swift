@testable import PrepvoxCore

let chatRequest = MessageRequest(
    model: "claude-sonnet-5-5", maxTokens: 1024, system: "You are an interviewer.",
    messages: [Message(role: .user, content: "[Interview starts]"), Message(role: .assistant, content: "Hello!"), Message(role: .user, content: "Hi")],
    effort: "low"
)

let structuredRequest = MessageRequest(
    model: "", maxTokens: 16000, system: "S", messages: [Message(role: .user, content: "plan")],
    effort: "high", jsonSchema: ["type": "object", "properties": ["url": ["type": "string"]]]
)

let claudeStreamSample = [
    #"{"type":"system","subtype":"init","tools":[],"mcp_servers":[],"model":"claude-sonnet-5-5"}"#,
    #"{"type":"stream_event","event":{"type":"message_start","message":{}}}"#,
    #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hel"}}}"#,
    #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"lo"}}}"#,
    #"{"type":"stream_event","event":{"type":"message_delta","delta":{"stop_reason":"end_turn"}}}"#,
    #"{"type":"assistant","message":{"content":[{"type":"text","text":"Hello"}]}}"#,
    #"{"type":"result","subtype":"success","is_error":false,"result":"Hello"}"#,
]
