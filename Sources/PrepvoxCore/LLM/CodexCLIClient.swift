import Foundation

public struct CodexCLIClient: LLMClient {
    private let executable: URL

    public init(executable: URL) {
        self.executable = executable
    }

    public func stream(_ request: MessageRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        let schemaFile = request.jsonSchema.map { _ in
            FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-schema-\(UUID().uuidString).json")
        }
        let events: AsyncThrowingStream<StreamEvent, Error>
        do {
            if let schemaFile, let schema = request.jsonSchema {
                try JSONEncoder().encode(schema).write(to: schemaFile)
            }
            let parser = CodexEventParser()
            events = try CLIProcess(executable: executable, arguments: Self.arguments(for: request, schemaFile: schemaFile),
                                    input: Data(CLITranscript.prompt(for: request.messages).utf8))
                .events(parse: parser.events(fromLine:))
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in events { continuation.yield(event) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
                if let schemaFile { try? FileManager.default.removeItem(at: schemaFile) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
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

    static func arguments(for request: MessageRequest, schemaFile: URL?) throws -> [String] {
        var arguments = ["-a", "never", "exec", "--json", "--sandbox", "read-only", "--ephemeral", "--ignore-user-config",
                         "--ignore-rules", "--skip-git-repo-check", "-C", CLIProcess.workDirectory.path]
        if !request.model.isEmpty { arguments += ["-m", request.model] }
        if let effort = request.effort { arguments += ["-c", "model_reasoning_effort=\"\(effort)\""] }
        if let system = request.system { arguments += ["-c", "developer_instructions=\(try tomlString(system))"] }
        if let schemaFile { arguments += ["--output-schema", schemaFile.path] }
        return arguments + ["-"]
    }

    private static func tomlString(_ text: String) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return String(decoding: try encoder.encode(text), as: UTF8.self)
    }
}

final class CodexEventParser: @unchecked Sendable {
    private var lastMessage = ""

    func events(fromLine line: String) throws -> [StreamEvent] {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return [] }
        switch object["type"] as? String {
        case "item.completed":
            if let item = object["item"] as? [String: Any], item["type"] as? String == "agent_message" {
                lastMessage = item["text"] as? String ?? ""
            }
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
