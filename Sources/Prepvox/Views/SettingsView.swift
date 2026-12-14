import SwiftUI
import PrepvoxCore

private enum SettingsPane: String, CaseIterable, Identifiable {
    case language, interview, conversation, prompt, audio, claude, elevenLabs

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .language: "Language"
        case .interview: "Interview"
        case .conversation: "Conversation"
        case .prompt: "Prompt"
        case .audio: "Audio"
        case .claude: "Claude"
        case .elevenLabs: "ElevenLabs"
        }
    }

    var systemImage: String {
        switch self {
        case .language: "globe"
        case .interview: "person.2"
        case .conversation: "bubble.left.and.bubble.right"
        case .prompt: "text.quote"
        case .audio: "waveform"
        case .claude: "sparkles"
        case .elevenLabs: "speaker.wave.3"
        }
    }
}

struct SettingsView: View {
    @State private var selection = SettingsPane.language

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("General") {
                    row(.language)
                    row(.audio)
                }
                Section("Interview") {
                    row(.interview)
                    row(.conversation)
                    row(.prompt)
                }
                Section("Services") {
                    row(.claude)
                    row(.elevenLabs)
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
        } detail: {
            detail
                .navigationTitle("Prepvox Settings")
        }
        .toolbar(removing: .sidebarToggle)
        .frame(minWidth: 820, minHeight: 560)
    }

    private func row(_ pane: SettingsPane) -> some View {
        HStack(spacing: 10) {
            Image(systemName: pane.systemImage)
                .foregroundStyle(.blue)
                .frame(width: 22, alignment: .center)
            Text(pane.title)
        }
        .tag(pane)
    }

    private var detail: some View {
        SettingsPage(title: selection.title) {
            switch selection {
            case .language: LanguagePane()
            case .interview: InterviewPane()
            case .conversation: ConversationPane()
            case .prompt: PromptPane()
            case .audio: AudioPane()
            case .claude: ClaudePane()
            case .elevenLabs: ElevenLabsPane()
            }
        }
    }
}

struct SettingsPage<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.largeTitle.bold())
                .padding(.horizontal, 20)
                .padding(.top, 8)
            content
        }
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct LanguagePane: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        Form {
            Section {
                SettingsRow("App language", subtitle: "Restart Prepvox to apply the change.", systemImage: "globe") {
                    Picker("App language", selection: $appState.settings.appLanguage) {
                        ForEach(AppLanguage.allCases, id: \.self) { language in
                            switch language {
                            case .system: Text("System").tag(language)
                            case .english: Text("English").tag(language)
                            }
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            } header: {
                Text("Language")
            }
        }
        .formStyle(.grouped)
    }
}

private struct InterviewPane: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        Form {
            Section {
                SettingsRow("Interview language", subtitle: "The language you practice in", systemImage: "text.bubble") {
                    Picker("Interview language", selection: $appState.settings.interviewLanguage) {
                        ForEach(LanguageOptions.interview, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                SettingsRow("Native language", subtitle: "Used for translations and feedback explanations", systemImage: "character.book.closed") {
                    Picker("Native language", selection: $appState.settings.nativeLanguage) {
                        ForEach(LanguageOptions.native, id: \.self) { Text(LanguageOptions.name($0)).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                TranslationStatusRow(source: appState.settings.interviewLanguage, target: appState.settings.nativeLanguage)
            } header: {
                Text("Languages")
            }
            Section {
                SettingsRow("Interview length", subtitle: "Default for new interviews", systemImage: "clock") {
                    HStack(spacing: 8) {
                        Text("\(appState.settings.durationMinutes) min").monospacedDigit()
                        Stepper("Interview length", value: $appState.settings.durationMinutes, in: 10...90, step: 5)
                            .labelsHidden()
                    }
                }
                SettingsRow("Transcript", subtitle: "Languages shown in the live transcript", systemImage: "translate") {
                    Picker("Transcript", selection: $appState.settings.transcriptMode) {
                        ForEach(TranscriptMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            } header: {
                Text("Defaults")
            }
        }
        .formStyle(.grouped)
    }
}

private struct ConversationPane: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        Form {
            Section {
                SettingsRow("Silence before your answer ends", subtitle: "How long the interviewer waits after you stop speaking", systemImage: "hourglass") {
                    HStack {
                        Slider(value: $appState.settings.silenceToCommit, in: 1.5...5.0, step: 0.5)
                            .frame(width: 180)
                        Text("\(appState.settings.silenceToCommit.formatted(.number.precision(.fractionLength(1)))) s")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Turn taking")
            }
        }
        .formStyle(.grouped)
    }
}

private struct PromptPane: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        Form {
            Section {
                TextEditor(text: $appState.settings.interviewerPrompt)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 280)
                HStack {
                    Spacer()
                    Button("Reset to default") {
                        appState.settings.interviewerPrompt = Prompts.defaultInterviewer
                    }
                }
            } header: {
                Text("Interviewer prompt")
            } footer: {
                Text("Describes how Claude conducts the interview.")
            }
        }
        .formStyle(.grouped)
    }
}

private struct ClaudePane: View {
    @Environment(AppState.self) private var appState

    private static let models: [(id: String, name: String)] = [
        ("claude-opus-5-5", "Claude Opus 5.5"),
        ("claude-sonnet-5-5", "Claude Sonnet 5.5"),
        ("claude-haiku-5-5", "Claude Haiku 5.5")
    ]

    var body: some View {
        @Bindable var appState = appState
        Form {
            Section {
                KeyRow(title: "Anthropic API key", placeholder: "sk-ant-…", account: Keychain.anthropicAccount) {
                    await KeyValidator().checkAnthropic($0)
                }
            } header: {
                Text("API key")
            } footer: {
                Link("Get a key at console.anthropic.com", destination: URL(string: "https://console.anthropic.com")!)
            }
            Section {
                SettingsRow("Plan & feedback", subtitle: "Builds the plan and the final report", systemImage: "doc.text.magnifyingglass") {
                    modelPicker("Plan & feedback", selection: $appState.settings.planModel)
                }
                SettingsRow("Interview", subtitle: "Talks with you live — faster models feel more natural", systemImage: "waveform.and.mic") {
                    modelPicker("Interview", selection: $appState.settings.interviewModel)
                }
            } header: {
                Text("Models")
            }
        }
        .formStyle(.grouped)
    }

    private func modelPicker(_ title: LocalizedStringKey, selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            ForEach(Self.models, id: \.id) { Text($0.name).tag($0.id) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }
}

private struct ElevenLabsPane: View {
    @Environment(AppState.self) private var appState
    @State private var voices: [ElevenLabsVoice] = []
    @State private var loadingVoices = false

    var body: some View {
        @Bindable var appState = appState
        Form {
            Section {
                KeyRow(title: "ElevenLabs API key", placeholder: "Your ElevenLabs key", account: Keychain.elevenLabsAccount) {
                    await KeyValidator().checkElevenLabs($0)
                } onSaved: {
                    Task { await loadVoices() }
                }
                SettingsRow("Voice", systemImage: "person.wave.2") {
                    if loadingVoices {
                        Text("Loading voices…").foregroundStyle(.secondary)
                    } else {
                        let listed = voices.filter { $0.id != ElevenLabsClient.defaultVoiceId }
                        Picker("Voice", selection: $appState.settings.elevenLabsVoiceId) {
                            Text("Eldrin (default)").tag(String?.none)
                            ForEach(listed) { Text($0.name).tag(String?.some($0.id)) }
                            if let id = appState.settings.elevenLabsVoiceId, !listed.contains(where: { $0.id == id }) {
                                Text("Unavailable voice").tag(String?.some(id))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                }
            } header: {
                Text("API key (optional)")
            } footer: {
                Text("When a key is set, Prepvox uses ElevenLabs for the interviewer's voice and for recognizing your speech.")
            }
        }
        .formStyle(.grouped)
        .task { await loadVoices() }
    }

    private func loadVoices() async {
        guard let key = Keychain.get(Keychain.elevenLabsAccount) else {
            voices = []
            return
        }
        loadingVoices = true
        voices = (try? await ElevenLabsClient(apiKey: key).voices()) ?? []
        loadingVoices = false
    }
}

private struct KeyRow: View {
    let title: LocalizedStringKey
    let placeholder: LocalizedStringKey
    let account: String
    let check: (String) async -> KeyCheck
    var onSaved: () -> Void = {}

    @State private var value = ""
    @State private var status = ""
    @State private var statusColor = Color.secondary
    @State private var checking = false

    var body: some View {
        SettingsRow(title, systemImage: "key.fill") {
            VStack(alignment: .trailing, spacing: 4) {
                HStack {
                    SecureField(title, text: $value, prompt: Text(placeholder))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                    Button("Save & Check") { Task { await saveAndCheck() } }
                        .fixedSize()
                        .disabled(checking)
                }
                if !status.isEmpty {
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(statusColor)
                }
            }
        }
        .onAppear { if value.isEmpty { value = Keychain.get(account) ?? "" } }
        .onChange(of: value) { status = "" }
    }

    private func saveAndCheck() async {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Keychain.set(trimmed.isEmpty ? nil : trimmed, for: account) else {
            show(String(localized: "Not saved to Keychain"), .red)
            return
        }
        onSaved()
        if trimmed.isEmpty {
            show(String(localized: "Removed"), .secondary)
            return
        }
        checking = true
        show(String(localized: "Checking..."), .secondary)
        let result = await check(trimmed)
        checking = false
        switch result {
        case .valid: show(String(localized: "Valid"), .green)
        case .invalid: show(String(localized: "Invalid key"), .red)
        case .unreachable(let reason): show(String(localized: "Unreachable: \(reason)"), .red)
        }
    }

    private func show(_ text: String, _ color: Color) {
        status = text
        statusColor = color
    }
}

extension TranscriptMode {
    var title: String {
        switch self {
        case .both: String(localized: "Both languages")
        case .original: String(localized: "Interview language only")
        case .translation: String(localized: "Native language only")
        }
    }
}
