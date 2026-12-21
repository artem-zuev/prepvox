import Foundation

public struct CodexCLIClient: LLMClient {
    private let executable: URL

    public init(executable: URL) {
        self.executable = executable
    }

    public func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        let instructionsFile = request.system.map { _ in CLIProcess.temporaryFile("instructions.txt") }
        let schemaFile = request.jsonSchema.map { _ in CLIProcess.temporaryFile("schema.json") }
        var files: [URL: Data] = [:]
        if let instructionsFile, let system = request.system { files[instructionsFile] = Data(system.utf8) }
        do {
            if let schemaFile, let schema = request.jsonSchema {
                let encoder = JSONEncoder()
                encoder.outputFormatting = .sortedKeys
                files[schemaFile] = try encoder.encode(schema)
            }
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
        let parser = CodexEventParser()
        return CLIProcess(executable: executable,
                          arguments: Self.arguments(for: request, instructionsFile: instructionsFile, schemaFile: schemaFile),
                          input: Data(CLITranscript.prompt(for: request.messages).utf8), files: files)
            .events(parse: parser.events(fromLine:))
    }

    public func check() async -> CLICheck {
        do {
            let version = try await CLIProcess(executable: executable, arguments: ["--version"]).run()
            guard version.status == 0 else { return .failed(version.output) }
            let login = try await CLIProcess(executable: executable, arguments: ["login", "status"]).run()
            return login.status == 0 ? .signedIn(version: version.output) : .signedOut(version: version.output)
        } catch LLMError.cliNotFound {
            return .notFound
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    public func models() async throws -> [String] {
        struct Catalog: Decodable {
            struct Model: Decodable {
                var slug: String
                var visibility: String?
            }
            var models: [Model]
        }
        let result = try await CLIProcess(executable: executable, arguments: ["debug", "models"]).run()
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(result.output.utf8))
        return catalog.models.filter { $0.visibility == "list" }.map(\.slug)
    }

    static func arguments(for request: MessageRequest, instructionsFile: URL?, schemaFile: URL?) -> [String] {
        var arguments = ["-a", "never", "exec", "--json", "--sandbox", "read-only", "--ephemeral", "--ignore-user-config",
                         "--ignore-rules", "--skip-git-repo-check", "-C", CLIProcess.workDirectory.path]
        if !request.model.isEmpty { arguments += ["-m", request.model] }
        if let effort = request.effort { arguments += ["-c", "model_reasoning_effort=\"\(effort)\""] }
        if let instructionsFile { arguments += ["-c", "model_instructions_file=\"\(instructionsFile.path)\""] }
        if let schemaFile { arguments += ["--output-schema", schemaFile.path] }
        return arguments + ["-"]
    }
}

final class CodexEventParser: @unchecked Sendable {
    private static let harmlessItems: Set = ["agent_message", "reasoning", "error"]

    private var lastMessage = ""

    func events(fromLine line: String) throws -> [StreamEvent] {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return [] }
        switch object["type"] as? String {
        case let event? where event.hasPrefix("item."):
            let item = object["item"] as? [String: Any]
            let type = item?["type"] as? String ?? "unknown"
            guard Self.harmlessItems.contains(type) else {
                throw LLMError.stream("Codex tried to use a tool (\(type)), so its answer was discarded")
            }
            if event == "item.completed", type == "agent_message" { lastMessage = item?["text"] as? String ?? "" }
            return []
        case "turn.completed":
            return [.textDelta(lastMessage), .stop(reason: "end_turn")]
        case "turn.failed":
            let message = (object["error"] as? [String: Any])?["message"] as? String ?? "Codex turn failed"
            throw Self.error(message)
        default:
            return []
        }
    }

    private static func error(_ message: String) -> LLMError {
        if message.contains("401") || message.localizedCaseInsensitiveContains("not logged in") {
            return .notSignedIn(message)
        }
        if message.contains("429") || message.localizedCaseInsensitiveContains("usage limit") {
            return .rateLimited(message)
        }
        return .stream(message)
    }
}
