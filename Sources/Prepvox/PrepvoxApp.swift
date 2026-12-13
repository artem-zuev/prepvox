import SwiftUI
import AppKit
import PrepvoxCore

@Observable @MainActor
final class AppState {
    let storage: Storage
    var settings: AppSettings {
        didSet { try? storage.saveSettings(settings) }
    }
    var interviews: [Interview] = []

    init(storage: Storage) {
        self.storage = storage
        self.settings = storage.loadSettings()
        reload()
    }

    func reload() {
        interviews = (try? storage.list()) ?? []
    }

    func create(_ setup: InterviewSetup) throws -> Interview {
        let interview = Interview(id: UUID(), createdAt: Date(), setup: setup, status: .draft, plan: nil, turns: [], report: nil)
        try storage.save(interview)
        reload()
        return interview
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
        WindowGroup { InterviewListView().environment(appState) }
        Settings { SettingsView().environment(appState) }
    }
}
