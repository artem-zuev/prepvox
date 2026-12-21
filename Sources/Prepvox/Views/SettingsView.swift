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
    private enum VoiceList {
        case noKey, loading, loaded([ElevenLabsVoice]), failed(String)
    }

    @Environment(AppState.self) private var appState
    @State private var voiceList = VoiceList.loading
    @State private var voicesRequest = 0
    @State private var preview = VoicePreviewPlayer()
    @State private var voiceIdInput = ""
    @State private var addingVoice = false
    @State private var addVoiceError: String?

    var body: some View {
        Form {
            Section {
                KeyRow(title: "ElevenLabs API key", placeholder: "Your ElevenLabs key", account: Keychain.elevenLabsAccount) {
                    await KeyValidator().checkElevenLabs($0)
                } onSaved: {
                    preview.stop()
                    voicesRequest += 1
                }
            } header: {
                Text("API key (optional)")
            } footer: {
                Text("When a key is set, Prepvox uses ElevenLabs for the interviewer's voice and for recognizing your speech.")
            }
            Section {
                voices
                if let errorMessage = preview.errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            } header: {
                Text("Voice")
            } footer: {
                if appState.activeSessionID != nil {
                    Text("Samples are off during an interview.")
                }
            }
        }
        .formStyle(.grouped)
        .task(id: voicesRequest) { await loadVoices() }
        .onChange(of: appState.settings.elevenLabsVoiceId) { preview.stop() }
        .onChange(of: appState.settings.outputDeviceUID) { preview.stop() }
        .onChange(of: appState.activeSessionID) {
            if appState.activeSessionID != nil { preview.stop() }
        }
        .onDisappear { preview.stop() }
    }

    @ViewBuilder
    private var voices: some View {
        switch voiceList {
        case .noKey:
            Text("Add an API key to choose a voice.").foregroundStyle(.secondary)
        case .loading:
            Text("Loading voices…").foregroundStyle(.secondary)
        case .failed(let message):
            HStack {
                Text(message).foregroundStyle(.red)
                Spacer()
                Button("Retry") { voicesRequest += 1 }
            }
        case .loaded(let voices):
            voiceIdRow(voices)
            voiceRow(Text("Eldrin (default)"), voice: voices.first { $0.id == ElevenLabsClient.defaultVoiceId }, selection: nil)
            ForEach(voices.filter { $0.id != ElevenLabsClient.defaultVoiceId }) { voice in
                voiceRow(Text(verbatim: voice.name), voice: voice, selection: voice.id)
            }
            if let id = appState.settings.elevenLabsVoiceId, !voices.contains(where: { $0.id == id }) {
                voiceRow(Text("Unavailable voice"), voice: nil, selection: id)
            }
        }
    }

    private func voiceIdRow(_ voices: [ElevenLabsVoice]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                TextField("Voice ID", text: $voiceIdInput, prompt: Text("Paste a voice ID from the ElevenLabs Voice Library"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await addVoice(voices) } }
                Button(addingVoice ? "Adding…" : "Add") { Task { await addVoice(voices) } }
                    .disabled(addingVoice || voiceIdInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let addVoiceError {
                Text(addVoiceError).font(.callout).foregroundStyle(.red)
            }
        }
    }

    private func voiceRow(_ title: Text, voice: ElevenLabsVoice?, selection: String?) -> some View {
        let sample = voice?.preview(for: appState.settings.interviewLanguage)
        let isPlaying = voice != nil && preview.playingVoiceId == voice?.id
        let isSelected = appState.settings.elevenLabsVoiceId == selection
        return HStack(spacing: 10) {
            TeacherPortrait(persona: voice?.persona, size: 28)
            Button {
                if isPlaying {
                    preview.stop()
                } else if let voice, let sample {
                    preview.play(voiceId: voice.id, url: sample.url, outputDeviceUID: appState.settings.outputDeviceUID)
                }
            } label: {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .frame(width: 16)
            }
            .buttonStyle(.borderless)
            .disabled(sample == nil || appState.activeSessionID != nil)
            .help(isPlaying ? "Stop sample" : "Play sample")
            Button {
                select(selection, persona: voice?.persona)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        title
                        if let traits = voice?.traits, !traits.isEmpty {
                            Text(verbatim: traits)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let language = sample?.language {
                        Text(LanguageOptions.name(language))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .opacity(isSelected ? 1 : 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    private func loadVoices() async {
        guard let key = Keychain.get(Keychain.elevenLabsAccount) else {
            voiceList = .noKey
            return
        }
        voiceList = .loading
        do {
            let voices = try await ElevenLabsClient(apiKey: key).voices()
            guard !Task.isCancelled else { return }
            voiceList = .loaded(voices)
            let selectedId = appState.settings.elevenLabsVoiceId ?? ElevenLabsClient.defaultVoiceId
            if let selected = voices.first(where: { $0.id == selectedId }), selected.persona != appState.settings.elevenLabsVoicePersona {
                appState.settings.elevenLabsVoicePersona = selected.persona
            }
        } catch {
            guard !Task.isCancelled else { return }
            voiceList = .failed(Self.message(for: error))
        }
    }

    private func select(_ id: String?, persona: VoicePersona?) {
        appState.settings.elevenLabsVoiceId = id == ElevenLabsClient.defaultVoiceId ? nil : id
        appState.settings.elevenLabsVoicePersona = persona
    }

    private func addVoice(_ voices: [ElevenLabsVoice]) async {
        let id = voiceIdInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !addingVoice, let key = Keychain.get(Keychain.elevenLabsAccount) else { return }
        addVoiceError = nil
        if let voice = voices.first(where: { $0.id == id }) {
            select(voice.id, persona: voice.persona)
            voiceIdInput = ""
            return
        }
        addingVoice = true
        defer { addingVoice = false }
        do {
            let client = ElevenLabsClient(apiKey: key)
            guard let addedId = try await client.addLibraryVoice(id: id) else {
                addVoiceError = String(localized: "No voice with this ID in your account or the ElevenLabs Voice Library.")
                return
            }
            let updated = try await client.voices()
            voiceList = .loaded(updated)
            select(addedId, persona: updated.first { $0.id == addedId }?.persona)
            voiceIdInput = ""
        } catch {
            addVoiceError = Self.message(for: error)
        }
    }

    private static func message(for error: Error) -> String {
        if let detail = (error as? ElevenLabsError)?.detail {
            return String(localized: "ElevenLabs: \(detail)")
        }
        return switch error {
        case ElevenLabsError.http(401, _): String(localized: "ElevenLabs rejected the key. Check it and save it again.")
        case ElevenLabsError.http(let status, _): String(localized: "ElevenLabs error (HTTP \(status)).")
        default: error.localizedDescription
        }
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
        case .off: String(localized: "Off")
        }
    }
}
