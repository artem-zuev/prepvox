import Foundation

public struct ClaudeCLIClient: LLMClient {
    private static let removedEnvironment = ["ANTHROPIC_", "CLAUDE_CODE_USE_"]

    private let executable: URL

    public init(executable: URL) {
        self.executable = executable
    }

    public func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        let systemPromptFile = CLIProcess.temporaryFile("system.txt")
        do {
            var process = process(try Self.arguments(for: request, systemPromptFile: systemPromptFile), input: CLITranscript.prompt(for: request.messages))
            process.files = [systemPromptFile: Data((request.system ?? "").utf8)]
            return process.events(parse: Self.events(fromLine:))
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
    }

    public func check() async -> CLICheck {
        do {
            let version = try await process(["--version"]).run()
            guard version.status == 0 else { return .failed(version.output) }
            let auth = try await process(["auth", "status"]).run()
            struct Status: Decodable { var loggedIn: Bool }
            let loggedIn = (try? JSONDecoder().decode(Status.self, from: Data(auth.output.utf8)))?.loggedIn ?? false
            return loggedIn ? .signedIn(version: version.output) : .signedOut(version: version.output)
        } catch LLMError.cliNotFound {
            return .notFound
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private func process(_ arguments: [String], input: String = "") -> CLIProcess {
        CLIProcess(executable: executable, arguments: arguments, input: Data(input.utf8), removedEnvironment: Self.removedEnvironment)
    }

    static func arguments(for request: MessageRequest, systemPromptFile: URL) throws -> [String] {
        var arguments = ["-p", "--tools", "", "--safe-mode", "--setting-sources", "", "--strict-mcp-config",
                         "--no-session-persistence", "--system-prompt-file", systemPromptFile.path]
        if !request.model.isEmpty { arguments += ["--model", request.model] }
        if let effort = request.effort { arguments += ["--effort", effort] }
        if let schema = request.jsonSchema {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            arguments += ["--output-format", "json", "--json-schema", String(decoding: try encoder.encode(schema), as: UTF8.self)]
        } else {
            arguments += ["--output-format", "stream-json", "--verbose", "--include-partial-messages"]
        }
        return arguments
    }

    static func events(fromLine line: String) throws -> [StreamEvent] {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return [] }
        switch object["type"] as? String {
        case "stream_event":
            guard let event = object["event"] else { return [] }
            return try AnthropicSSEParser.event(fromJSON: JSONSerialization.data(withJSONObject: event)).map { [$0] } ?? []
        case "result":
            if object["is_error"] as? Bool == true { throw error(from: object) }
            guard let output = object["structured_output"], !(output is NSNull) else { return [.stop(reason: "end_turn")] }
            let json = try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed])
            return [.textDelta(String(decoding: json, as: UTF8.self)), .stop(reason: "end_turn")]
        default:
            return []
        }
    }

    private static func error(from result: [String: Any]) -> LLMError {
        let message = result["result"] as? String ?? "Claude CLI error"
        let status = result["api_error_status"] as? Int
        if status == 401 || status == 403 || message.localizedCaseInsensitiveContains("not logged in") {
            return .notSignedIn(message)
        }
        if status == 429 || message.localizedCaseInsensitiveContains("usage limit") {
            return .rateLimited(message)
        }
        return .stream(message)
    }
}
