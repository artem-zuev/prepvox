import Foundation
import Testing
@testable import PrepvoxCore

private func isAlive(_ pid: pid_t) -> Bool {
    kill(pid, 0) == 0
}

private func waitUntilDead(_ pid: pid_t) async -> Bool {
    let deadline = Date().addingTimeInterval(20)
    while isAlive(pid), Date() < deadline { try? await Task.sleep(for: .milliseconds(20)) }
    return !isAlive(pid)
}

@Suite(.serialized) final class CLIProcessTests {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-test-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func fakeCLI(_ body: String) throws -> URL {
        let url = directory.appendingPathComponent("\(UUID().uuidString).sh")
        try ("#!/bin/sh\n" + body).write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    private func recordedPID() throws -> pid_t {
        let text = try String(contentsOf: directory.appendingPathComponent("pid"), encoding: .utf8)
        return try #require(pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)))
    }

    @Test func fakeClaudeStreamsReplyAndReadsTranscript() async throws {
        let inputFile = directory.appendingPathComponent("stdin")
        let script = "cat > '\(inputFile.path)'\n" + claudeStreamSample.map { "echo '\($0)'" }.joined(separator: "\n") + "\n"
        let client = ClaudeCLIClient(executable: try fakeCLI(script))
        let (events, error) = await collect(client.stream(chatRequest))
        #expect(error == nil)
        #expect(events.prefix(3) == [.textDelta("Hel"), .textDelta("lo"), .stop(.finished)])
        #expect(try String(contentsOf: inputFile, encoding: .utf8) == CLITranscript.prompt(for: chatRequest.messages))
    }

    @Test func fakeCodexDecodesStructuredReply() async throws {
        let script = #"""
        cat > /dev/null
        echo '{"type":"turn.started"}'
        echo '{"type":"item.completed","item":{"id":"i","type":"agent_message","text":"{\"url\":\"u\"}"}}'
        echo '{"type":"turn.completed"}'
        """#
        let client = CodexCLIClient(executable: try fakeCLI(script))
        let value: [String: String] = try await client.decode(structuredRequest)
        #expect(value == ["url": "u"])
    }

    @Test func codexFilesArePrivateAndGoneWhenTheStreamEnds() async throws {
        let report = directory.appendingPathComponent("report")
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
        let (_, error) = await collect(CodexCLIClient(executable: try fakeCLI(script)).stream(structuredRequest))
        #expect(error == nil)
        let seen = try String(contentsOf: report, encoding: .utf8).split(separator: "\n").map { $0.split(separator: " ", maxSplits: 2).map(String.init) }
        #expect(seen.map { $0[0] } == ["600", "600"])
        #expect(seen.map { $0[2] } == ["S", #"{"properties":{"url":{"type":"string"}},"type":"object"}"#])
        #expect(!seen.contains { FileManager.default.fileExists(atPath: $0[1]) })
    }

    @Test func claudeReadsTheSystemPromptFromAPrivateFile() async throws {
        let report = directory.appendingPathComponent("report")
        let script = """
        cat > /dev/null
        while [ "$1" != "--system-prompt-file" ]; do shift; done
        echo "$(stat -f %Lp "$2") $2 $(cat "$2")" > '\(report.path)'
        """
        let (_, error) = await collect(ClaudeCLIClient(executable: try fakeCLI(script)).stream(chatRequest))
        #expect(error == nil)
        let seen = try String(contentsOf: report, encoding: .utf8).trimmingCharacters(in: .newlines).split(separator: " ", maxSplits: 2).map(String.init)
        #expect(seen[0] == "600")
        #expect(seen[2] == "You are an interviewer.")
        #expect(!FileManager.default.fileExists(atPath: seen[1]))
    }

    @Test func toolActionStopsCodex() async throws {
        let pidFile = directory.appendingPathComponent("pid")
        let script = "echo $$ > '\(pidFile.path)'\necho '{\"type\":\"item.started\",\"item\":{\"type\":\"command_execution\"}}'\nexec sleep 30\n"
        let (events, error) = await collect(CodexCLIClient(executable: try fakeCLI(script)).stream(chatRequest))
        #expect(events.isEmpty)
        #expect(error as? LLMError == .stream("Codex tried to use a tool (command_execution), so its answer was discarded"))
        let pid = try recordedPID()
        #expect(await waitUntilDead(pid))
    }

    @Test func nonZeroExitThrowsStderr() async throws {
        let client = ClaudeCLIClient(executable: try fakeCLI("cat > /dev/null\necho 'boom' >&2\nexit 3\n"))
        let (_, error) = await collect(client.stream(chatRequest))
        #expect(error as? LLMError == .stream("boom"))
    }

    @Test func checkExplainsWhyTheCLIDoesNotStart() async throws {
        #expect(await ClaudeCLIClient(executable: try fakeCLI("echo 'bad cpu' >&2\nexit 1\n")).check() == .failed("bad cpu"))
        #expect(await CodexCLIClient(executable: try fakeCLI("exit 7\n")).check() == .failed("exit status 7"))
        #expect(await CodexCLIClient(executable: URL(fileURLWithPath: "/nonexistent/codex")).check() == .notFound)
    }

    @Test func missingExecutableThrowsNotFound() async {
        let client = ClaudeCLIClient(executable: URL(fileURLWithPath: "/nonexistent/claude"))
        let (_, error) = await collect(client.stream(chatRequest))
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
        let pidFile = directory.appendingPathComponent("pid")
        let script = "echo $$ > '\(pidFile.path)'\necho '\(claudeStreamSample[2])'\nexec sleep 30\n"
        let client = ClaudeCLIClient(executable: try fakeCLI(script))
        for try await event in client.stream(chatRequest) {
            #expect(event == .textDelta("Hel"))
            break
        }
        let pid = try recordedPID()
        #expect(await waitUntilDead(pid))
    }

    @Test func cliIgnoringTerminateIsKilled() async throws {
        let pidFile = directory.appendingPathComponent("pid")
        let script = "trap '' TERM\necho $$ > '\(pidFile.path)'\necho '\(claudeStreamSample[2])'\nwhile true; do sleep 0.2; done\n"
        let client = ClaudeCLIClient(executable: try fakeCLI(script))
        for try await _ in client.stream(chatRequest) { break }
        let cancelled = Date()
        let pid = try recordedPID()
        #expect(await waitUntilDead(pid))
        #expect(Date().timeIntervalSince(cancelled) > CLIProcess.terminationGrace / 2)
    }
}
