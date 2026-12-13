import Foundation

public struct Storage: Sendable {
    private let baseURL: URL

    public init(baseURL: URL) {
        self.baseURL = baseURL
    }

    public static func applicationSupport() throws -> Storage {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let base = support.appendingPathComponent("Prepvox")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return Storage(baseURL: base)
    }

    public func save(_ interview: Interview) throws {
        let directory = interviewDirectory(interview.id)
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("answers"), withIntermediateDirectories: true)
        try encode(interview).write(to: directory.appendingPathComponent("interview.json"), options: .atomic)
    }

    public func load(id: UUID) throws -> Interview {
        try JSONDecoder().decode(Interview.self, from: Data(contentsOf: interviewDirectory(id).appendingPathComponent("interview.json")))
    }

    public func list() throws -> [Interview] {
        let root = baseURL.appendingPathComponent("interviews")
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let entries = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        return entries
            .compactMap { UUID(uuidString: $0.lastPathComponent) }
            .compactMap { try? load(id: $0) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func answerAudioURL(interviewId: UUID, turnId: Int) -> URL {
        interviewDirectory(interviewId).appendingPathComponent("answers/\(turnId).m4a")
    }

    public static let sessionAudioFile = "answers/session.m4a"

    public func sessionAudioURL(interviewId: UUID) -> URL {
        interviewDirectory(interviewId).appendingPathComponent(Self.sessionAudioFile)
    }

    public func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsURL),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data)
        else { return AppSettings() }
        return settings
    }

    public func saveSettings(_ settings: AppSettings) throws {
        try FileManager.default.createDirectory(at: baseURL, withIntermediateDirectories: true)
        try encode(settings).write(to: settingsURL, options: .atomic)
    }

    public func markInProgressAsInterrupted() throws -> [UUID] {
        var ids: [UUID] = []
        for var interview in try list() where interview.status == .inProgress {
            interview.status = .interrupted
            try save(interview)
            ids.append(interview.id)
        }
        return ids
    }

    private var settingsURL: URL {
        baseURL.appendingPathComponent("settings.json")
    }

    private func interviewDirectory(_ id: UUID) -> URL {
        baseURL.appendingPathComponent("interviews/\(id.uuidString)")
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(value)
    }
}
