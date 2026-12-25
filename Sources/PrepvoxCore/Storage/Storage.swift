import Foundation

public struct Storage: Sendable {
    private let baseURL: URL
    private let remove: @Sendable (URL) throws -> Void

    init(baseURL: URL, remove: @escaping @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) {
        self.baseURL = baseURL
        self.remove = remove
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
        try ids(in: "interviews")
            .compactMap { try? load(id: $0) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func save(_ course: Course) throws {
        let directory = courseDirectory(course.id)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try encode(course).write(to: directory.appendingPathComponent("course.json"), options: .atomic)
    }

    func loadCourse(id: UUID) throws -> Course {
        try JSONDecoder().decode(Course.self, from: Data(contentsOf: courseDirectory(id).appendingPathComponent("course.json")))
    }

    public func listCourses() throws -> [Course] {
        try ids(in: "courses")
            .compactMap { try? loadCourse(id: $0) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func delete(id: UUID) throws {
        try discard(interviewDirectory(id))
    }

    public func deleteCourse(id: UUID) throws {
        for session in try list() where session.course?.courseId == id {
            try delete(id: session.id)
        }
        try discard(courseDirectory(id))
    }

    public static let sessionAudioFile = "answers/session.m4a"

    public func sessionAudioURL(interviewId: UUID) -> URL {
        interviewDirectory(interviewId).appendingPathComponent(Self.sessionAudioFile)
    }

    public func studyGuideURL(interviewId: UUID) -> URL {
        interviewDirectory(interviewId).appendingPathComponent("study-guide.md")
    }

    public func loadStudyGuide(interviewId: UUID) -> String? {
        try? String(contentsOf: studyGuideURL(interviewId: interviewId), encoding: .utf8)
    }

    public func saveStudyGuide(_ markdown: String, interviewId: UUID) throws {
        let explanations = explanationsURL(interviewId: interviewId)
        let previous = FileManager.default.contents(atPath: explanations.path)
        if FileManager.default.fileExists(atPath: explanations.path) { try FileManager.default.removeItem(at: explanations) }
        do {
            try Data(markdown.utf8).write(to: studyGuideURL(interviewId: interviewId), options: .atomic)
        } catch {
            try? previous?.write(to: explanations, options: .atomic)
            throw error
        }
    }

    public func loadPracticeMaterial(interviewId: UUID) throws -> String {
        try String(contentsOf: practiceMaterialURL(interviewId: interviewId), encoding: .utf8)
    }

    public func savePracticeMaterial(_ markdown: String, interviewId: UUID) throws {
        try FileManager.default.createDirectory(at: interviewDirectory(interviewId), withIntermediateDirectories: true)
        try Data(markdown.utf8).write(to: practiceMaterialURL(interviewId: interviewId), options: .atomic)
    }

    public func loadExplanations(interviewId: UUID) throws -> [StudyGuideExplanation] {
        let url = explanationsURL(interviewId: interviewId)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([StudyGuideExplanation].self, from: Data(contentsOf: url))
    }

    public func saveExplanations(_ explanations: [StudyGuideExplanation], interviewId: UUID) throws {
        try encode(explanations).write(to: explanationsURL(interviewId: interviewId), options: .atomic)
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

    private func practiceMaterialURL(interviewId: UUID) -> URL {
        interviewDirectory(interviewId).appendingPathComponent("practice-material.md")
    }

    private func explanationsURL(interviewId: UUID) -> URL {
        interviewDirectory(interviewId).appendingPathComponent("study-guide-explanations.json")
    }

    private var settingsURL: URL {
        baseURL.appendingPathComponent("settings.json")
    }

    private func interviewDirectory(_ id: UUID) -> URL {
        baseURL.appendingPathComponent("interviews/\(id.uuidString)")
    }

    private func courseDirectory(_ id: UUID) -> URL {
        baseURL.appendingPathComponent("courses/\(id.uuidString)")
    }

    private func discard(_ directory: URL) throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try remove(directory)
    }

    private func ids(in folder: String) throws -> [UUID] {
        let root = baseURL.appendingPathComponent(folder)
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .compactMap { UUID(uuidString: $0.lastPathComponent) }
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(value)
    }
}
