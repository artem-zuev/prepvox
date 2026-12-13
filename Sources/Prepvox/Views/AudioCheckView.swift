import SwiftUI
import AppKit
import PrepvoxCore

@Observable @MainActor
final class AudioCheckModel {
    private(set) var isRunning = false
    private(set) var level = 0.0
    private(set) var isSpeaking = false
    private(set) var partialText = ""
    private(set) var finalText = ""
    private(set) var errorMessage: String?
    private(set) var microphoneDenied = false

    private let microphone = Microphone()
    private let player = PCMPlayer()
    private var recognizer: AppleSpeechRecognizer?
    private var synthesizer: AppleSpeechSynthesizer?
    private var outputDeviceUID: String?
    private var detector = VoiceActivityDetector(sensitivity: 0.5)
    private var startedAt: TimeInterval = 0

    func start(language: String, sensitivity: Double, inputDeviceUID: String?) async {
        guard !isRunning else { return }
        let recognizer = AppleSpeechRecognizer(locale: Locale(identifier: language))
        self.recognizer = recognizer
        isRunning = true
        errorMessage = nil
        microphoneDenied = false
        partialText = ""
        finalText = ""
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
                errorMessage = String(localized: "Speech recognition stopped: \(failure.localizedDescription)")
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
        microphone.stop()
        await recognizer.stop()
    }

    func speak(_ text: String, language: String, outputDeviceUID: String?) {
        if let synthesizer, synthesizer.language == language, self.outputDeviceUID == outputDeviceUID {
            synthesizer.enqueue(text)
            return
        }
        synthesizer?.stop()
        player.setOutputDevice(uid: outputDeviceUID)
        self.outputDeviceUID = outputDeviceUID
        let synthesizer = AppleSpeechSynthesizer(language: language, player: player)
        self.synthesizer = synthesizer
        synthesizer.enqueue(text)
    }

    private func handleLevel(_ rms: Float, at time: TimeInterval) {
        guard isRunning else { return }
        level = Double(min(rms * 10, 1))
        switch detector.process(rms: rms, at: time - startedAt) {
        case .voiceStarted:
            isSpeaking = true
        case .voiceStopped:
            isSpeaking = false
            recognizer?.commitSegment()
        default:
            break
        }
    }

    private func handle(_ event: ListenerEvent) {
        switch event {
        case .partial(let text):
            partialText = text
        case .final(let text, _):
            partialText = ""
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

struct AudioCheckView: View {
    @Environment(AppState.self) private var appState
    @State private var model = AudioCheckModel()
    @State private var phrase = "Hello! Tell me about yourself."

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(model.isRunning ? "Stop" : "Start") {
                    Task {
                        if model.isRunning {
                            await model.stop()
                        } else {
                            await model.start(
                                language: appState.settings.interviewLanguage,
                                sensitivity: appState.settings.vadSensitivity,
                                inputDeviceUID: appState.settings.inputDeviceUID
                            )
                        }
                    }
                }
                ProgressView(value: model.level)
                Text(model.isSpeaking ? "Speaking" : "Silent")
                    .foregroundStyle(model.isSpeaking ? .green : .secondary)
                    .frame(width: 70)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.finalText)
                    Text(model.partialText).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(8)
            }
            .frame(maxHeight: .infinity)
            .background(.background.secondary, in: .rect(cornerRadius: 6))
            HStack {
                TextField("Phrase", text: $phrase)
                Button("Speak") { model.speak(phrase, language: appState.settings.interviewLanguage, outputDeviceUID: appState.settings.outputDeviceUID) }
                    .disabled(phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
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
            Text("First run may download speech models.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .onDisappear { Task { await model.stop() } }
    }
}
