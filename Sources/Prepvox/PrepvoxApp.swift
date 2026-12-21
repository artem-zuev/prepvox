import SwiftUI
import AppKit
import PrepvoxCore

@Observable @MainActor
final class AppState {
    let storage: Storage
    var settings: AppSettings {
        didSet {
            try? storage.saveSettings(settings)
            if settings.appLanguage != oldValue.appLanguage { Self.apply(settings.appLanguage) }
        }
    }
    var interviews: [Interview] = []
    var courses: [Course] = []
    var activeSessionID: UUID?
    var sidebar = Sidebar.interviews
    var selectedInterviewID: UUID?
    var selectedCourseID: UUID?
    var reportStatus: [UUID: ReportStatus] = [:]

    enum Sidebar: Hashable {
        case interviews, courses
    }

    enum ReportStatus: Equatable {
        case generating
        case failed(String)
    }

    init(storage: Storage) {
        self.storage = storage
        self.settings = storage.loadSettings()
        reload()
    }

    private static func apply(_ language: AppLanguage) {
        if let identifier = language.localeIdentifier {
            UserDefaults.standard.set([identifier], forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        }
    }

    func reload() {
        interviews = (try? storage.list()) ?? []
        courses = (try? storage.listCourses()) ?? []
    }

    func create(_ setup: InterviewSetup) throws -> Interview {
        let interview = Interview(id: UUID(), createdAt: Date(), setup: setup, status: .draft, plan: nil, turns: [], report: nil)
        try save(interview)
        return interview
    }

    func generateReport(for id: UUID) {
        guard reportStatus[id] != .generating,
              let interview = interviews.first(where: { $0.id == id }),
              interview.turns.contains(where: { $0.speaker == .candidate && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { return }
        let settings = settings
        let client: any LLMClient
        do {
            client = try llmClient(for: .background)
        } catch {
            reportStatus[id] = .failed(LLMErrorMessage.text(for: error, provider: settings.backgroundModel.provider))
            return
        }
        reportStatus[id] = .generating
        Task {
            do {
                let generator = CourseGenerator(client: client, model: settings.backgroundModel)
                switch interview.mode {
                case .interview:
                    let report = try await FeedbackGenerator(client: client).makeReport(interview: interview, settings: settings)
                    try update(interview: id) { $0.report = report }
                case .placement:
                    try await assessPlacement(interview, generator: generator)
                case .lesson:
                    try await reviewLesson(interview, generator: generator)
                }
                reportStatus[id] = nil
            } catch {
                reportStatus[id] = .failed(LLMErrorMessage.text(for: error, provider: settings.backgroundModel.provider))
            }
        }
    }

    func save(_ interview: Interview) throws {
        try storage.save(interview)
        if let index = interviews.firstIndex(where: { $0.id == interview.id }) {
            interviews[index] = interview
        } else {
            interviews.insert(interview, at: 0)
        }
    }

    @discardableResult
    func update(interview id: UUID, _ change: (inout Interview) -> Void) throws -> Interview? {
        guard var interview = interviews.first(where: { $0.id == id }) else { return nil }
        change(&interview)
        try save(interview)
        return interview
    }

    func isBusy(_ id: UUID) -> Bool {
        activeSessionID == id || reportStatus[id] == .generating
    }

    func rename(interview id: UUID, to title: String) throws {
        try update(interview: id) { $0.setup.title = title }
    }

    func delete(interview id: UUID) throws {
        guard !isBusy(id) else { return }
        do {
            try storage.delete(id: id)
        } catch {
            reload()
            throw error
        }
        interviews.removeAll { $0.id == id }
        reportStatus[id] = nil
        if selectedInterviewID == id { selectedInterviewID = nil }
    }
}

@main
struct PrepvoxApp: App {
    @State private var appState: AppState

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        Self.removeRequestCache()
        let storage: Storage
        do {
            storage = try Storage.applicationSupport()
        } catch {
            fatalError("Cannot open application support storage: \(error)")
        }
        _ = try? storage.markInProgressAsInterrupted()
        _appState = State(initialValue: AppState(storage: storage))
    }

    private static func removeRequestCache() {
        guard let bundleId = Bundle.main.bundleIdentifier else { return }
        let directory = URL.cachesDirectory.appending(path: bundleId)
        for name in ["Cache.db", "Cache.db-shm", "Cache.db-wal", "fsCachedData"] {
            try? FileManager.default.removeItem(at: directory.appending(path: name))
        }
    }

    var body: some Scene {
        Window("Prepvox", id: "main") { InterviewListView().environment(appState) }
        WindowGroup("Interview", id: "session", for: UUID.self) { $id in
            if let id { SessionView(interviewId: id) }
        }
        .commandsRemoved()
        .restorationBehavior(.disabled)
        .environment(appState)
        Window("Prepvox Settings", id: "settings") { SettingsView().environment(appState) }
            .restorationBehavior(.disabled)
            .commands {
                CommandGroup(replacing: .appSettings) { SettingsCommand() }
            }
    }
}

private struct SettingsCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Settings…") { openWindow(id: "settings") }
            .keyboardShortcut(",")
    }
}
