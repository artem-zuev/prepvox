import SwiftUI
import AppKit
import CoreAudio
import PrepvoxCore

@Observable @MainActor
final class AudioTestModel {
    private(set) var inputs: [AudioDevice] = AudioDevices.inputs()
    private(set) var outputs: [AudioDevice] = AudioDevices.outputs()
    private(set) var isRunning = false
    private(set) var level = 0.0
    private(set) var threshold: Double?
    private(set) var isSpeaking = false
    private(set) var partialText = ""
    private(set) var finalText = ""
    private(set) var errorMessage: String?
    private(set) var microphoneDenied = false

    private let microphone = Microphone()
    private let player = PCMPlayer()
    private var recognizer: (any LiveRecognizer)?
    private var synthesizer: (any SpeechOutput)?
    private var speechSetup: SpeechSetup?
    private var detector = VoiceActivityDetector(sensitivity: 0.5)
    private var startedAt: TimeInterval = 0
    private var observation: AudioDevicesObservation?

    func refreshDevices() {
        inputs = AudioDevices.inputs()
        outputs = AudioDevices.outputs()
    }

    func watchDevices() {
        refreshDevices()
        observation = AudioDevices.observeChanges { [weak self] in
            Task { @MainActor in self?.refreshDevices() }
        }
    }

    func unwatchDevices() {
        observation = nil
    }

    func start(language: String, sensitivity: Double, inputDeviceUID: String?) async {
        guard !isRunning else { return }
        let recognizer: any LiveRecognizer = if let key = Keychain.get(Keychain.elevenLabsAccount) {
            ElevenLabsRecognizer(client: ElevenLabsClient(apiKey: key), language: language)
        } else {
            AppleSpeechRecognizer(locale: Locale(identifier: language))
        }
        self.recognizer = recognizer
        isRunning = true
        errorMessage = nil
        microphoneDenied = false
        partialText = ""
        finalText = ""
        threshold = nil
        detector = VoiceActivityDetector(sensitivity: sensitivity)
        do {
            guard await Microphone.requestPermission() else {
                microphoneDenied = true
                throw MicrophoneDeniedError()
            }
            try await recognizer.prepare()
            guard self.recognizer === recognizer else { return }
            let events = try await recognizer.start()
            guard self.recognizer === recognizer else {
                await recognizer.stop()
                return
            }
            Task { [weak self] in
                for await event in events {
                    guard let self, self.recognizer === recognizer else { return }
                    self.handle(event)
                }
                guard let self, self.recognizer === recognizer, let failure = recognizer.failure else { return }
                errorMessage = String(localized: "Speech recognition stopped: \(Self.message(for: failure))")
            }
            recognizer.setListening(true)
            startedAt = ProcessInfo.processInfo.systemUptime
            try microphone.start(
                deviceUID: inputDeviceUID,
                onBuffer: { recognizer.append($0) },
                onLevel: { [weak self] rms in
                    let time = ProcessInfo.processInfo.systemUptime
                    Task { @MainActor in self?.handleLevel(rms, at: time) }
                }
            )
        } catch {
            errorMessage = error.localizedDescription
            await stop()
        }
    }

    func stop() async {
        synthesizer?.stop()
        guard let recognizer else { return }
        self.recognizer = nil
        isRunning = false
        isSpeaking = false
        level = 0
        threshold = nil
        microphone.stop()
        await recognizer.stop()
    }

    func updateSensitivity(_ sensitivity: Double) {
        detector.setSensitivity(sensitivity)
        threshold = detector.threshold.map(LevelMeter.scale)
    }

    func restart(language: String, sensitivity: Double, inputDeviceUID: String?) async {
        guard isRunning else { return }
        await stop()
        await start(language: language, sensitivity: sensitivity, inputDeviceUID: inputDeviceUID)
    }

    private struct SpeechSetup: Equatable {
        let language: String
        let voiceId: String?
        let outputDeviceUID: String?
        let elevenLabsKey: String?
    }

    func speak(_ text: String, language: String, voiceId: String?, outputDeviceUID: String?) {
        let setup = SpeechSetup(language: language, voiceId: voiceId, outputDeviceUID: outputDeviceUID,
                                elevenLabsKey: Keychain.get(Keychain.elevenLabsAccount))
        if let synthesizer, speechSetup == setup {
            synthesizer.enqueue(text)
            return
        }
        synthesizer?.stop()
        player.setOutputDevice(uid: outputDeviceUID)
        speechSetup = setup
        let synthesizer = makeSynthesizer(for: setup)
        self.synthesizer = synthesizer
        synthesizer.enqueue(text)
    }

    private func makeSynthesizer(for setup: SpeechSetup) -> any SpeechOutput {
        guard let key = setup.elevenLabsKey else {
            return AppleSpeechSynthesizer(language: setup.language, player: player)
        }
        let synthesizer = ElevenLabsSynthesizer(client: ElevenLabsClient(apiKey: key), voiceId: setup.voiceId ?? ElevenLabsClient.defaultVoiceId, player: player)
        synthesizer.onFailure = { [weak self] in self?.errorMessage = Self.message(for: $0) }
        return synthesizer
    }

    private static func message(for error: Error) -> String {
        switch error as? ElevenLabsError {
        case .http(let status, let body): String(localized: "ElevenLabs error (HTTP \(status)): \(body)")
        case .socket(let message): String(localized: "ElevenLabs error: \(message)")
        case nil: error.localizedDescription
        }
    }

    private func handleLevel(_ rms: Float, at time: TimeInterval) {
        guard isRunning else { return }
        level = LevelMeter.scale(rms)
        let event = detector.process(rms: rms, at: time - startedAt)
        threshold = detector.threshold.map(LevelMeter.scale)
        switch event {
        case .voiceStarted:
            isSpeaking = true
        case .voiceStopped:
            isSpeaking = false
            recognizer?.commitSegment()
        default:
            break
        }
    }

    private static func hasContent(_ text: String) -> Bool {
        text.contains { $0.isLetter || $0.isNumber }
    }

    private func handle(_ event: ListenerEvent) {
        switch event {
        case .partial(let text):
            guard Self.hasContent(text) else { return }
            partialText = text
        case .final(let text, _):
            partialText = ""
            guard Self.hasContent(text) else { return }
            let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { return }
            finalText += finalText.isEmpty ? line : "\n" + line
        default:
            break
        }
    }
}

private struct MicrophoneDeniedError: LocalizedError {
    var errorDescription: String? { String(localized: "Microphone access is denied") }
}

struct AudioPane: View {
    @Environment(AppState.self) private var appState
    @State private var model = AudioTestModel()
    @State private var phrase = "Hello! Tell me about yourself."

    var body: some View {
        @Bindable var appState = appState
        Form {
            Section {
                SettingsRow("Microphone", subtitle: Self.deviceSubtitle(for: appState.settings.inputDeviceUID, in: model.inputs, defaultID: AudioDevices.defaultInputID()), systemImage: "mic.fill") {
                    devicePicker("Microphone", devices: model.inputs, selection: $appState.settings.inputDeviceUID)
                }
                SettingsRow("Speakers or headphones", subtitle: Self.deviceSubtitle(for: appState.settings.outputDeviceUID, in: model.outputs, defaultID: AudioDevices.defaultOutputID()), systemImage: "speaker.wave.2.fill") {
                    devicePicker("Speakers or headphones", devices: model.outputs, selection: $appState.settings.outputDeviceUID)
                }
            } header: {
                Text("Devices")
            } footer: {
                Text("Headphones are recommended: the interviewer's voice won't be picked up by your microphone.")
            }
            Section {
                SettingsRow("Sensitivity", subtitle: "Higher picks up quieter speech", systemImage: "dial.medium") {
                    Slider(value: $appState.settings.vadSensitivity, in: 0...1)
                        .frame(width: 180)
                }
                HStack {
                    LevelMeter(level: model.level, threshold: model.threshold, isSpeaking: model.isSpeaking)
                    Text(model.isSpeaking ? "Speaking" : "Silent")
                        .foregroundStyle(model.isSpeaking ? .green : .secondary)
                        .frame(width: 70, alignment: .trailing)
                }
                if !model.isRunning {
                    Text("Start the microphone test to see the level.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Microphone level")
            }
            Section {
                SettingsRow("Test microphone", subtitle: "Speak in your interview language", systemImage: "waveform.badge.mic") {
                    if model.isRunning {
                        Button("Stop") { Task { await model.stop() } }
                    } else {
                        Button("Start") { Task { await startTest() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(appState.activeSessionID != nil)
                    }
                }
                transcript
                SettingsRow("Test voice", subtitle: "Plays through the selected output", systemImage: "speaker.wave.3") {
                    Button("Speak") {
                        model.speak(phrase, language: appState.settings.interviewLanguage, voiceId: appState.settings.elevenLabsVoiceId, outputDeviceUID: appState.settings.outputDeviceUID)
                    }
                    .fixedSize()
                    .disabled(appState.activeSessionID != nil || phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                TextField("Phrase", text: $phrase)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                if let errorMessage = model.errorMessage {
                    HStack {
                        Text(errorMessage).foregroundStyle(.red)
                        if model.microphoneDenied {
                            Button("Open System Settings") {
                                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                            }
                        }
                    }
                }
                Text(appState.activeSessionID == nil ? "The first run may download speech models." : "Tests are off during an interview.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Test")
            }
        }
        .formStyle(.grouped)
        .onAppear { model.watchDevices() }
        .onDisappear {
            model.unwatchDevices()
            Task { await model.stop() }
        }
        .onChange(of: appState.settings.vadSensitivity) {
            model.updateSensitivity(appState.settings.vadSensitivity)
        }
        .onChange(of: appState.activeSessionID) {
            if appState.activeSessionID != nil { Task { await model.stop() } }
        }
        .onChange(of: appState.settings.inputDeviceUID) {
            Task { await restartTest() }
        }
    }

    private var transcript: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                if model.finalText.isEmpty && model.partialText.isEmpty {
                    Text("Your words will appear here.").foregroundStyle(.tertiary)
                }
                Text(model.finalText)
                Text(model.partialText).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
            .padding(8)
        }
        .frame(minHeight: 120)
        .background(.background.secondary, in: .rect(cornerRadius: 6))
    }

    static func deviceSubtitle(for uid: String?, in devices: [AudioDevice], defaultID: AudioDeviceID?) -> LocalizedStringKey {
        if let uid {
            return devices.contains { $0.uid == uid } ? "Selected device" : "Not connected — using the system default"
        }
        guard let name = devices.first(where: { $0.id == defaultID })?.name else { return "Using the system default" }
        return LocalizedStringKey(String(localized: "Using \(name)"))
    }

    private func devicePicker(_ title: LocalizedStringKey, devices: [AudioDevice], selection: Binding<String?>) -> some View {
        Picker(title, selection: selection) {
            Text("System default").tag(String?.none)
            ForEach(devices) { Text($0.name).tag(String?.some($0.uid)) }
            if let uid = selection.wrappedValue, !devices.contains(where: { $0.uid == uid }) {
                Text("Disconnected device").tag(String?.some(uid))
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }

    private func startTest() async {
        await model.start(
            language: appState.settings.interviewLanguage,
            sensitivity: appState.settings.vadSensitivity,
            inputDeviceUID: appState.settings.inputDeviceUID
        )
    }

    private func restartTest() async {
        await model.restart(
            language: appState.settings.interviewLanguage,
            sensitivity: appState.settings.vadSensitivity,
            inputDeviceUID: appState.settings.inputDeviceUID
        )
    }
}
