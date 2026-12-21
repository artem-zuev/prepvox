import Foundation

public enum CLICheck: Equatable, Sendable {
    case signedIn(version: String)
    case signedOut(version: String)
    case notFound
    case failed(String)
}

public enum CLILocator {
    public static func find(_ name: String, configured: String) -> URL? {
        let configured = (configured.trimmingCharacters(in: .whitespaces) as NSString).expandingTildeInPath
        if !configured.isEmpty { return executable(configured) }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin"].lazy.compactMap { executable("\($0)/\(name)") }.first
    }

    private static func executable(_ path: String) -> URL? {
        FileManager.default.isExecutableFile(atPath: path) ? URL(fileURLWithPath: path) : nil
    }
}

enum CLITranscript {
    static func prompt(for messages: [Message]) -> String {
        if messages.count == 1, let only = messages.first { return only.content }
        let turns = messages.map { "<\($0.role.rawValue)>\n\($0.content)\n</\($0.role.rawValue)>" }.joined(separator: "\n\n")
        return "The conversation so far:\n\n\(turns)\n\nWrite only your next reply as the assistant, without tags."
    }
}

struct CLIProcess: Sendable {
    static let terminationGrace = 2.0
    static let workDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-cli", isDirectory: true)

    struct Failure: Error {
        var status: Int32
        var stderr: String

        var message: String {
            let text = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? "exit status \(status)" : String(text.suffix(500))
        }
    }

    var executable: URL
    var arguments: [String]
    var input = Data()
    var files: [URL: Data] = [:]
    var removedEnvironment: [String] = []

    static func temporaryFile(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("prepvox-\(UUID().uuidString)-\(name)")
    }

    func events(parse: @escaping @Sendable (String) throws -> [StreamEvent]) -> AsyncThrowingStream<StreamEvent, Error> {
        let lines = lines()
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await line in lines {
                        for event in try parse(line) { continuation.yield(event) }
                    }
                    continuation.finish()
                } catch let failure as Failure {
                    continuation.finish(throwing: LLMError.stream(failure.message))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func run() async throws -> (status: Int32, output: String) {
        var output: [String] = []
        do {
            for try await line in lines() { output.append(line) }
            return (0, output.joined(separator: "\n"))
        } catch let failure as Failure {
            return (failure.status, output.isEmpty ? failure.message : output.joined(separator: "\n"))
        }
    }

    func lines() -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.environment = environment()
            process.currentDirectoryURL = Self.workDirectory
            let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = stderr
            let (exit, exitContinuation) = AsyncStream<Int32>.makeStream()
            process.terminationHandler = {
                exitContinuation.yield($0.terminationStatus)
                exitContinuation.finish()
            }
            do {
                try FileManager.default.createDirectory(at: Self.workDirectory, withIntermediateDirectories: true)
                try writeFiles()
            } catch {
                removeFiles()
                continuation.finish(throwing: error)
                return
            }
            do {
                try process.run()
            } catch {
                removeFiles()
                continuation.finish(throwing: LLMError.cliNotFound(executable.path))
                return
            }
            let running = RunningProcess(process)
            let input = input
            let task = Task {
                async let errors = Self.readAll(stderr.fileHandleForReading)
                _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                try? stdin.fileHandleForWriting.write(contentsOf: input)
                try? stdin.fileHandleForWriting.close()
                do {
                    for try await line in stdout.fileHandleForReading.bytes.lines { continuation.yield(line) }
                } catch {
                    removeFiles()
                    continuation.finish(throwing: error)
                    return
                }
                var status: Int32 = 0
                for await value in exit { status = value }
                let errorText = await errors
                removeFiles()
                if status == 0 {
                    continuation.finish()
                } else {
                    continuation.finish(throwing: Failure(status: status, stderr: errorText))
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
                running.stop()
                removeFiles()
            }
        }
    }

    private func writeFiles() throws {
        for (url, data) in files {
            guard FileManager.default.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
        }
    }

    private func removeFiles() {
        for url in files.keys { try? FileManager.default.removeItem(at: url) }
    }

    private func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment.filter { key, _ in
            !removedEnvironment.contains { key.hasPrefix($0) }
        }
        let directories = [executable.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin"]
        environment["PATH"] = (directories + [environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"]).joined(separator: ":")
        return environment
    }

    private static func readAll(_ handle: FileHandle) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: String(decoding: handle.readDataToEndOfFile(), as: UTF8.self))
            }
        }
    }
}

private final class RunningProcess: @unchecked Sendable {
    private let process: Process

    init(_ process: Process) {
        self.process = process
    }

    func stop() {
        guard process.isRunning else { return }
        process.terminate()
        DispatchQueue.global().asyncAfter(deadline: .now() + CLIProcess.terminationGrace) { [self] in
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }
}
