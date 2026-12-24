import SwiftUI
import AppKit
import PrepvoxCore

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
        WindowGroup("Session", id: "session", for: UUID.self) { $id in
            if let id { SessionView(interviewId: id) }
        }
        .commandsRemoved()
        .restorationBehavior(.disabled)
        .environment(appState)
        WindowGroup("Study Guide", id: "study-guide", for: UUID.self) { $id in
            if let id { StudyGuideView(interviewId: id) }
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
