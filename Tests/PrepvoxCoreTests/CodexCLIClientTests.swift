import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct CodexCLIClientTests {
    @Test func arguments() throws {
        let request = MessageRequest(model: "gpt-6.1-sol", maxTokens: 10, system: "S",
                                     messages: [Message(role: .user, content: "x")], effort: "high")
        let arguments = CodexCLIClient.arguments(for: request, instructionsFile: URL(fileURLWithPath: "/tmp/instructions.txt"),
                                                 schemaFile: URL(fileURLWithPath: "/tmp/schema.json"))
        #expect(arguments == ["-a", "never", "exec", "--json", "--sandbox", "read-only", "--ephemeral", "--ignore-user-config",
                              "--ignore-rules", "--skip-git-repo-check", "-C", CLIProcess.workDirectory.path,
                              "-m", "gpt-6.1-sol", "-c", #"model_reasoning_effort="high""#,
                              "-c", #"model_instructions_file="/tmp/instructions.txt""#,
                              "--output-schema", "/tmp/schema.json", "-"])
    }

    @Test func parsesJSONLAndKeepsTheLastAgentMessage() throws {
        let parser = CodexEventParser()
        let lines = [
            #"{"type":"thread.started","thread_id":"t"}"#,
            #"{"type":"turn.started"}"#,
            #"{"type":"item.completed","item":{"id":"item_0","type":"error","message":"Model metadata not found"}}"#,
            #"{"type":"error","message":"Reconnecting... 1/5"}"#,
            #"{"type":"item.completed","item":{"id":"item_1","type":"agent_message","text":"Let me think."}}"#,
            #"{"type":"item.completed","item":{"id":"item_2","type":"agent_message","text":"{\"a\":1}"}}"#,
            #"{"type":"turn.completed","usage":{"input_tokens":1}}"#,
        ]
        let events = try lines.flatMap(parser.events(fromLine:))
        #expect(events == [.textDelta(#"{"a":1}"#), .stop(.finished)])
    }

    @Test(arguments: ["command_execution", "file_change", "mcp_tool_call", "web_search", "something_new"])
    func anyToolActionFailsTheTurn(type: String) {
        for event in ["item.started", "item.completed"] {
            let line = #"{"type":"\#(event)","item":{"id":"item_1","type":"\#(type)"}}"#
            #expect(throws: LLMError.stream("Codex tried to use a tool (\(type)), so its answer was discarded")) {
                try CodexEventParser().events(fromLine: line)
            }
        }
    }

    @Test func reasoningIsNotAnAction() throws {
        #expect(try CodexEventParser().events(fromLine: #"{"type":"item.completed","item":{"id":"i","type":"reasoning","text":"…"}}"#).isEmpty)
    }

    @Test func mapsTurnFailures() {
        let unauthorized = #"{"type":"turn.failed","error":{"message":"unexpected status 401 Unauthorized: Missing bearer"}}"#
        let limit = #"{"type":"turn.failed","error":{"message":"You've hit your usage limit."}}"#
        let model = #"{"type":"turn.failed","error":{"message":"The 'x' model is not supported"}}"#
        #expect(throws: LLMError.notSignedIn("unexpected status 401 Unauthorized: Missing bearer")) { try CodexEventParser().events(fromLine: unauthorized) }
        #expect(throws: LLMError.rateLimited("You've hit your usage limit.")) { try CodexEventParser().events(fromLine: limit) }
        #expect(throws: LLMError.stream("The 'x' model is not supported")) { try CodexEventParser().events(fromLine: model) }
    }
}
