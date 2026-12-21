import Foundation
import Testing
@testable import PrepvoxCore

private func fakeCLI(_ body: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-fake-\(UUID().uuidString).sh")
    try ("#!/bin/sh\n" + body).write(to: url, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    return url
}

private func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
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

private func isAlive(_ pid: pid_t) -> Bool {
    kill(pid, 0) == 0
}

private func waitUntilDead(_ pid: pid_t, seconds: Double) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if !isAlive(pid) { return true }
        try? await Task.sleep(for: .milliseconds(50))
    }
    return !isAlive(pid)
}

private let chat = MessageRequest(
    model: "claude-sonnet-5-5", maxTokens: 1024, system: "You are an interviewer.",
    messages: [Message(role: .user, content: "[Interview starts]"), Message(role: .assistant, content: "Hello!"), Message(role: .user, content: "Hi")],
    effort: "low"
)

private let structured = MessageRequest(
    model: "", maxTokens: 16000, system: "S", messages: [Message(role: .user, content: "plan")],
    effort: "high", jsonSchema: ["type": "object", "properties": ["url": ["type": "string"]]]
)

private let claudeStreamSample = [
    #"{"type":"system","subtype":"init","tools":[],"mcp_servers":[],"model":"claude-sonnet-5-5"}"#,
    #"{"type":"stream_event","event":{"type":"message_start","message":{}}}"#,
    #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hel"}}}"#,
    #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"lo"}}}"#,
    #"{"type":"stream_event","event":{"type":"message_delta","delta":{"stop_reason":"end_turn"}}}"#,
    #"{"type":"assistant","message":{"content":[{"type":"text","text":"Hello"}]}}"#,
    #"{"type":"result","subtype":"success","is_error":false,"result":"Hello"}"#,
]

@Suite struct CLITranscriptTests {
    @Test func singleMessageIsSentAsIs() {
        #expect(CLITranscript.prompt(for: [Message(role: .user, content: "plan")]) == "plan")
    }

    @Test func historyIsATaggedTranscript() {
        let prompt = CLITranscript.prompt(for: chat.messages)
        #expect(prompt.contains("<user>\n[Interview starts]\n</user>\n\n<assistant>\nHello!\n</assistant>\n\n<user>\nHi\n</user>"))
        #expect(prompt.hasSuffix("Write only your next reply as the assistant, without tags."))
    }

    @Test func locatorUsesConfiguredPath() {
        #expect(CLILocator.find("claude", configured: "/bin/sh")?.path == "/bin/sh")
        #expect(CLILocator.find("claude", configured: "/nonexistent/claude") == nil)
    }
}

@Suite struct ClaudeCLIClientTests {
    @Test func chatArguments() throws {
        let arguments = try ClaudeCLIClient.arguments(for: chat, systemPromptFile: URL(fileURLWithPath: "/tmp/system.txt"))
        #expect(arguments == ["-p", "--tools", "", "--safe-mode", "--setting-sources", "", "--strict-mcp-config",
                              "--no-session-persistence", "--system-prompt-file", "/tmp/system.txt",
                              "--model", "claude-sonnet-5-5", "--effort", "low",
                              "--output-format", "stream-json", "--verbose", "--include-partial-messages"])
        #expect(!arguments.contains("--bare"))
    }

    @Test func structuredArgumentsUseJSONSchemaAndSkipEmptyModel() throws {
        let arguments = try ClaudeCLIClient.arguments(for: structured, systemPromptFile: URL(fileURLWithPath: "/tmp/system.txt"))
        #expect(!arguments.contains("--model"))
        #expect(Array(arguments.suffix(4)) == ["--output-format", "json", "--json-schema",
                                               #"{"properties":{"url":{"type":"string"}},"type":"object"}"#])
    }

    @Test func parsesStreamJSON() throws {
        let events = try claudeStreamSample.flatMap(ClaudeCLIClient.events(fromLine:))
        #expect(events == [.textDelta("Hel"), .textDelta("lo"), .stop(reason: "end_turn"), .stop(reason: "end_turn")])
    }

    @Test func parsesStructuredOutput() throws {
        let line = #"{"type":"result","subtype":"success","is_error":false,"result":"{…}","structured_output":{"b":[1],"a":"x/y"}}"#
        #expect(try ClaudeCLIClient.events(fromLine: line) == [.textDelta(#"{"a":"x/y","b":[1]}"#), .stop(reason: "end_turn")])
    }

    @Test func mapsResultErrors() {
        let signedOut = #"{"type":"result","is_error":true,"api_error_status":null,"result":"Not logged in · Please run /login"}"#
        let limit = #"{"type":"result","is_error":true,"api_error_status":429,"result":"Rate limited"}"#
        let model = #"{"type":"result","is_error":true,"api_error_status":404,"result":"There's an issue with the selected model"}"#
        #expect(throws: LLMError.notSignedIn("Not logged in · Please run /login")) { try ClaudeCLIClient.events(fromLine: signedOut) }
        #expect(throws: LLMError.rateLimited("Rate limited")) { try ClaudeCLIClient.events(fromLine: limit) }
        #expect(throws: LLMError.stream("There's an issue with the selected model")) { try ClaudeCLIClient.events(fromLine: model) }
    }

    @Test func ignoresNonJSONLines() throws {
        #expect(try ClaudeCLIClient.events(fromLine: "[claude-code:warning] something").isEmpty)
    }
}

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
        #expect(events == [.textDelta(#"{"a":1}"#), .stop(reason: "end_turn")])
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

@Suite(.serialized) struct CLIProcessTests {
    @Test func fakeClaudeStreamsReplyAndReadsTranscript() async throws {
        let inputFile = FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-stdin-\(UUID().uuidString)")
        let script = "cat > '\(inputFile.path)'\n" + claudeStreamSample.map { "echo '\($0)'" }.joined(separator: "\n") + "\n"
        let client = ClaudeCLIClient(executable: try fakeCLI(script))
        let (events, error) = await collect(client.stream(chat))
        #expect(error == nil)
        #expect(events.prefix(3) == [.textDelta("Hel"), .textDelta("lo"), .stop(reason: "end_turn")])
        #expect(try String(contentsOf: inputFile, encoding: .utf8) == CLITranscript.prompt(for: chat.messages))
    }

    @Test func fakeCodexDecodesStructuredReply() async throws {
        let script = #"""
        cat > /dev/null
        echo '{"type":"turn.started"}'
        echo '{"type":"item.completed","item":{"id":"i","type":"agent_message","text":"{\"url\":\"u\"}"}}'
        echo '{"type":"turn.completed"}'
        """#
        let client = CodexCLIClient(executable: try fakeCLI(script))
        let value: [String: String] = try await client.decode(structured)
        #expect(value == ["url": "u"])
    }

    @Test func codexFilesArePrivateAndGoneWhenTheStreamEnds() async throws {
        let report = try temporaryDirectory().appendingPathComponent("report")
        let script = #"""
        cat > /dev/null
        for argument in "$@"; do
          case "$argument" in
            model_instructions_file=*) file=${argument#*=}; file=${file#\"}; file=${file%\"} ;;
            /*.json) file=$argument ;;
            *) continue ;;
          esac
          echo "$(stat -f %Lp "$file") $file $(cat "$file")" >> 'REPORT'
        done
        echo '{"type":"turn.completed"}'
        """#.replacingOccurrences(of: "REPORT", with: report.path)
        let (_, error) = await collect(CodexCLIClient(executable: try fakeCLI(script)).stream(structured))
        #expect(error == nil)
        let seen = try String(contentsOf: report, encoding: .utf8).split(separator: "\n").map { $0.split(separator: " ", maxSplits: 2).map(String.init) }
        #expect(seen.map { $0[0] } == ["600", "600"])
        #expect(seen.map { $0[2] } == ["S", #"{"properties":{"url":{"type":"string"}},"type":"object"}"#])
        #expect(!seen.contains { FileManager.default.fileExists(atPath: $0[1]) })
    }

    @Test func claudeReadsTheSystemPromptFromAPrivateFile() async throws {
        let report = try temporaryDirectory().appendingPathComponent("report")
        let script = """
        cat > /dev/null
        while [ "$1" != "--system-prompt-file" ]; do shift; done
        echo "$(stat -f %Lp "$2") $2 $(cat "$2")" > '\(report.path)'
        """
        let (_, error) = await collect(ClaudeCLIClient(executable: try fakeCLI(script)).stream(chat))
        #expect(error == nil)
        let seen = try String(contentsOf: report, encoding: .utf8).trimmingCharacters(in: .newlines).split(separator: " ", maxSplits: 2).map(String.init)
        #expect(seen[0] == "600")
        #expect(seen[2] == "You are an interviewer.")
        #expect(!FileManager.default.fileExists(atPath: seen[1]))
    }

    @Test func toolActionStopsCodex() async throws {
        let pidFile = try temporaryDirectory().appendingPathComponent("pid")
        let script = "echo $$ > '\(pidFile.path)'\necho '{\"type\":\"item.started\",\"item\":{\"type\":\"command_execution\"}}'\nexec sleep 30\n"
        let (events, error) = await collect(CodexCLIClient(executable: try fakeCLI(script)).stream(chat))
        #expect(events.isEmpty)
        #expect(error as? LLMError == .stream("Codex tried to use a tool (command_execution), so its answer was discarded"))
        let pid = try #require(pid_t(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(await waitUntilDead(pid, seconds: 1))
    }

    @Test func nonZeroExitThrowsStderr() async throws {
        let client = ClaudeCLIClient(executable: try fakeCLI("cat > /dev/null\necho 'boom' >&2\nexit 3\n"))
        let (_, error) = await collect(client.stream(chat))
        #expect(error as? LLMError == .stream("boom"))
    }

    @Test func checkExplainsWhyTheCLIDoesNotStart() async throws {
        #expect(await ClaudeCLIClient(executable: try fakeCLI("echo 'bad cpu' >&2\nexit 1\n")).check() == .failed("bad cpu"))
        #expect(await CodexCLIClient(executable: try fakeCLI("exit 7\n")).check() == .failed("exit status 7"))
        #expect(await CodexCLIClient(executable: URL(fileURLWithPath: "/nonexistent/codex")).check() == .notFound)
    }

    @Test func missingExecutableThrowsNotFound() async {
        let client = ClaudeCLIClient(executable: URL(fileURLWithPath: "/nonexistent/claude"))
        let (_, error) = await collect(client.stream(chat))
        #expect(error as? LLMError == .cliNotFound("/nonexistent/claude"))
    }

    @Test func removesAnthropicEnvironment() async throws {
        setenv("ANTHROPIC_API_KEY", "leak", 1)
        defer { unsetenv("ANTHROPIC_API_KEY") }
        let process = CLIProcess(executable: try fakeCLI("echo \"key=${ANTHROPIC_API_KEY:-none}\"\n"), arguments: [],
                                 removedEnvironment: ["ANTHROPIC_"])
        #expect(try await process.run().output == "key=none")
    }

    @Test func cancellingTheStreamTerminatesTheCLI() async throws {
        let pidFile = FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-pid-\(UUID().uuidString)")
        let script = "echo $$ > '\(pidFile.path)'\necho '\(claudeStreamSample[2])'\nexec sleep 30\n"
        let client = ClaudeCLIClient(executable: try fakeCLI(script))
        for try await event in client.stream(chat) {
            #expect(event == .textDelta("Hel"))
            break
        }
        let pid = try #require(pid_t(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(await waitUntilDead(pid, seconds: 1))
    }

    @Test func cliIgnoringTerminateIsKilled() async throws {
        let pidFile = FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-pid-\(UUID().uuidString)")
        let script = "trap '' TERM\necho $$ > '\(pidFile.path)'\necho '\(claudeStreamSample[2])'\nwhile true; do sleep 0.2; done\n"
        let client = ClaudeCLIClient(executable: try fakeCLI(script))
        for try await _ in client.stream(chat) { break }
        let pid = try #require(pid_t(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        try await Task.sleep(for: .milliseconds(500))
        #expect(isAlive(pid))
        #expect(await waitUntilDead(pid, seconds: CLIProcess.terminationGrace + 2))
    }
}
