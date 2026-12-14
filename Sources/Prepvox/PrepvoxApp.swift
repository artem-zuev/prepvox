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
    var activeSessionID: UUID?
    var selectedInterviewID: UUID?
    var reportStatus: [UUID: ReportStatus] = [:]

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
        guard let key = Keychain.get(Keychain.anthropicAccount), !key.isEmpty else {
            reportStatus[id] = .failed(String(localized: "Add your Anthropic API key in Settings"))
            return
        }
        reportStatus[id] = .generating
        let settings = settings
        Task {
            do {
                let report = try await FeedbackGenerator(client: ClaudeClient(apiKey: key)).makeReport(interview: interview, settings: settings)
                if var current = interviews.first(where: { $0.id == id }) {
                    current.report = report
                    try save(current)
                }
                reportStatus[id] = nil
            } catch {
                reportStatus[id] = .failed(ClaudeErrorMessage.text(for: error))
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
}

@main
struct PrepvoxApp: App {
    @State private var appState: AppState

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        let storage: Storage
        do {
            storage = try Storage.applicationSupport()
        } catch {
            fatalError("Cannot open application support storage: \(error)")
        }
        _ = try? storage.markInProgressAsInterrupted()
        _appState = State(initialValue: AppState(storage: storage))
    }

    var body: some Scene {
        Window("Prepvox", id: "main") { InterviewListView().environment(appState) }
        WindowGroup("Interview", id: "session", for: UUID.self) { $id in
            if let id { SessionView(interviewId: id) }
        }
        .commandsRemoved()
        .restorationBehavior(.disabled)
        .environment(appState)
        Settings { SettingsView().environment(appState) }
    }
}
