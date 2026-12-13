import SwiftUI
import AppKit

@main
struct PrepvoxApp: App {
    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup { Text("Prepvox") }
    }
}
