import SwiftUI
import AppKit
import PrepvoxCore

struct SessionView: View {
    let interviewId: UUID
    @Environment(AppState.self) private var appState
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var model: SessionModel?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let model {
                content(for: model)
            } else {
                ProgressView()
            }
        }
        .frame(minWidth: 880, minHeight: 560)
        .navigationTitle(displayTitle)
        .toolbar {
            if let model, model.phase == .running, let interview = model.interview {
                ToolbarItem(placement: .primaryAction) {
                    Text(verbatim: "\(clockText(model.elapsedSeconds)) / \(clockText(interview.setup.durationMinutes * 60))")
                        .monospacedDigit()
                        .padding(.horizontal, 10)
                }
            }
        }
        .task(id: attempt) {
            let model = self.model ?? SessionModel(interviewId: interviewId, appState: appState)
            self.model = model
            await model.prepare()
        }
        .onDisappear { model?.close() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in model?.close() }
    }

    @ViewBuilder
    private func content(for model: SessionModel) -> some View {
        switch model.phase {
        case .preparing:
            ProgressView("Preparing your interview…")
        case .missing:
            Text("Interview not found").foregroundStyle(.secondary)
        case .failed(let message):
            VStack(spacing: 12) {
                Text(message).foregroundStyle(.red)
                Button("Retry") { attempt += 1 }
            }
            .padding()
        case .lobby, .blocked:
            if let interview = model.interview { lobby(model, setup: interview.setup) }
        case .running:
            if let controller = model.controller { LiveSessionView(model: model, controller: controller) }
        case .finished:
            finished(model)
        }
    }

    private func lobby(_ model: SessionModel, setup: InterviewSetup) -> some View {
        let settings = appState.settings
        let inputs = AudioDevices.inputs()
        let outputs = AudioDevices.outputs()
        return Card {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(displayTitle).font(.title2.bold())
                    Text("\(LanguageOptions.name(setup.interviewLanguage)) → \(LanguageOptions.name(setup.nativeLanguage)) · \(setup.durationMinutes) min")
                        .foregroundStyle(.secondary)
                }
                SettingsRow("Microphone", subtitle: AudioPane.deviceSubtitle(for: settings.inputDeviceUID, in: inputs, defaultID: AudioDevices.defaultInputID()), systemImage: "mic.fill") {
                    selectedDeviceName(settings.inputDeviceUID, in: inputs)
                }
                SettingsRow("Speakers or headphones", subtitle: AudioPane.deviceSubtitle(for: settings.outputDeviceUID, in: outputs, defaultID: AudioDevices.defaultOutputID()), systemImage: "speaker.wave.2.fill") {
                    selectedDeviceName(settings.outputDeviceUID, in: outputs)
                }
                SettingsRow("Use headphones so the interviewer's voice doesn't reach your microphone.", systemImage: "headphones", tint: .orange)
                if let error = model.lobbyError {
                    HStack {
                        Text(error).foregroundStyle(.red)
                        if model.microphoneDenied {
                            Button("Open System Settings") {
                                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
                            }
                        }
                    }
                }
                if model.phase == .blocked {
                    Label("Finish the other interview first.", systemImage: "hourglass")
                        .foregroundStyle(.secondary)
                } else {
                    Button { Task { await model.begin() } } label: {
                        Label(model.isStarting ? "Starting…" : "Begin interview", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.extraLarge)
                    .disabled(model.isStarting)
                }
            }
        }
        .frame(maxWidth: 520)
        .padding(24)
    }

    @ViewBuilder
    private func selectedDeviceName(_ uid: String?, in devices: [AudioDevice]) -> some View {
        if let name = devices.first(where: { $0.uid == uid })?.name {
            Text(name).foregroundStyle(.secondary)
        }
    }

    private func finished(_ model: SessionModel) -> some View {
        Card {
            VStack(spacing: 14) {
                IconTile(systemImage: "checkmark", tint: .green, size: 44)
                Text("Interview finished").font(.title2.bold())
                Text("Feedback arrives in a later version").foregroundStyle(.secondary)
                HStack(spacing: 32) {
                    stat("\(model.controller?.turns.count ?? 0)", title: "Turns")
                    stat(clockText(model.elapsedSeconds), title: "Duration")
                }
                Button("Close") { dismissWindow() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: 420)
        .padding(24)
    }

    private func stat(_ value: String, title: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title.bold()).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var displayTitle: String {
        appState.interviews.first(where: { $0.id == interviewId })?.setup.displayTitle ?? String(localized: "Untitled")
    }
}
