import SwiftUI
import PrepvoxCore

struct SettingsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        TabView {
            KeysSettingsTab()
                .tabItem { Label("Keys", systemImage: "key") }
            Form {
                Picker("Plan & feedback", selection: $appState.settings.planModel) {
                    ForEach(Self.models, id: \.self) { Text($0).tag($0) }
                }
                Picker("Interview", selection: $appState.settings.interviewModel) {
                    ForEach(Self.models, id: \.self) { Text($0).tag($0) }
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Models", systemImage: "cpu") }
            Form {
                Picker("Interview language", selection: $appState.settings.interviewLanguage) {
                    ForEach(LanguageOptions.interview, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
                }
                Picker("Native language", selection: $appState.settings.nativeLanguage) {
                    ForEach(LanguageOptions.native, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
                }
                Stepper("Duration: \(appState.settings.durationMinutes) min", value: $appState.settings.durationMinutes, in: 10...90, step: 5)
                VStack(alignment: .leading) {
                    Text("Silence before the turn ends: \(appState.settings.silenceToCommit.formatted(.number.precision(.fractionLength(1)))) s")
                    Slider(value: $appState.settings.silenceToCommit, in: 1.5...5.0, step: 0.5)
                }
                VStack(alignment: .leading) {
                    Text("Microphone sensitivity")
                    Slider(value: $appState.settings.vadSensitivity, in: 0...1)
                }
                Toggle("Show translation", isOn: $appState.settings.showTranslation)
            }
            .formStyle(.grouped)
            .tabItem { Label("Conversation", systemImage: "bubble.left.and.bubble.right") }
            VStack(alignment: .leading) {
                TextEditor(text: $appState.settings.interviewerPrompt)
                    .font(.body.monospaced())
                Button("Reset to default") {
                    appState.settings.interviewerPrompt = Prompts.defaultInterviewer
                }
            }
            .padding()
            .tabItem { Label("Prompt", systemImage: "text.alignleft") }
            AudioCheckView()
                .tabItem { Label("Audio check", systemImage: "waveform") }
        }
        .frame(width: 560, height: 480)
    }

    private static let models = ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"]
}

private struct KeysSettingsTab: View {
    var body: some View {
        Form {
            KeyField(title: "Anthropic API key", account: Keychain.anthropicAccount) { await KeyValidator().checkAnthropic($0) }
            KeyField(title: "ElevenLabs API key (optional)", account: Keychain.elevenLabsAccount) { await KeyValidator().checkElevenLabs($0) }
        }
        .formStyle(.grouped)
    }
}

private struct KeyField: View {
    let title: LocalizedStringKey
    let account: String
    let check: (String) async -> KeyCheck

    @State private var value = ""
    @State private var status = ""
    @State private var checking = false

    var body: some View {
        Section(title) {
            SecureField(title, text: $value)
            HStack {
                Button("Save & Check") { Task { await saveAndCheck() } }
                    .disabled(checking)
                Text(status).foregroundStyle(.secondary)
            }
        }
        .onAppear { if value.isEmpty { value = Keychain.get(account) ?? "" } }
        .onChange(of: value) { status = "" }
    }

    private func saveAndCheck() async {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Keychain.set(trimmed.isEmpty ? nil : trimmed, for: account) else {
            status = String(localized: "Not saved to Keychain")
            return
        }
        if trimmed.isEmpty {
            status = String(localized: "Removed")
            return
        }
        checking = true
        status = String(localized: "Checking...")
        let result = await check(trimmed)
        checking = false
        switch result {
        case .valid: status = String(localized: "Valid")
        case .invalid: status = String(localized: "Invalid key")
        case .unreachable(let reason): status = String(localized: "Unreachable: \(reason)")
        }
    }
}
