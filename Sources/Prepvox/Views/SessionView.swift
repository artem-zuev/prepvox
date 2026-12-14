import SwiftUI
import AppKit
import PrepvoxCore

struct SessionView: View {
    let interviewId: UUID
    @Environment(AppState.self) private var appState
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow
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
            if let interview = model.interview { LobbyView(model: model, title: displayTitle, interview: interview) }
        case .running:
            if let controller = model.controller { LiveSessionView(model: model, controller: controller) }
        case .finished:
            finished(model)
        }
    }

    private func finished(_ model: SessionModel) -> some View {
        Card {
            VStack(spacing: 14) {
                IconTile(systemImage: "checkmark", tint: .green, size: 44)
                Text("Interview finished").font(.title2.bold())
                reportState
                HStack(spacing: 32) {
                    stat("\(model.controller?.turns.count ?? 0)", title: "Turns")
                    stat(clockText(model.elapsedSeconds), title: "Duration")
                }
                if let error = model.saveError {
                    Text(error).foregroundStyle(.red)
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

    @ViewBuilder
    private var reportState: some View {
        if appState.interviews.first(where: { $0.id == interviewId })?.report != nil {
            VStack(spacing: 10) {
                Text("Your feedback is ready").foregroundStyle(.secondary)
                Button {
                    appState.selectedInterviewID = interviewId
                    openWindow(id: "main")
                    dismissWindow()
                } label: {
                    Label("Show report", systemImage: "doc.text.magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        } else {
            switch appState.reportStatus[interviewId] {
            case .generating:
                VStack(spacing: 6) {
                    ProgressView()
                    Text("Analyzing your interview… This usually takes a minute or two.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            case .failed(let message):
                VStack(spacing: 8) {
                    Text(message).foregroundStyle(.red)
                    Button("Try again") { appState.generateReport(for: interviewId) }
                }
            case nil:
                EmptyView()
            }
        }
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

private struct LobbyDevices {
    let inputs = AudioDevices.inputs()
    let outputs = AudioDevices.outputs()
    let defaultInputID = AudioDevices.defaultInputID()
    let defaultOutputID = AudioDevices.defaultOutputID()
}

private struct LobbyView: View {
    let model: SessionModel
    let title: String
    let interview: Interview
    @Environment(AppState.self) private var appState
    @State private var devices: LobbyDevices?

    var body: some View {
        let setup = interview.setup
        let settings = appState.settings
        Card {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title2.bold())
                    Text("\(LanguageOptions.name(setup.interviewLanguage)) → \(LanguageOptions.name(setup.nativeLanguage)) · \(setup.durationMinutes) min")
                        .foregroundStyle(.secondary)
                }
                if let devices {
                    SettingsRow("Microphone", subtitle: AudioPane.deviceSubtitle(for: settings.inputDeviceUID, in: devices.inputs, defaultID: devices.defaultInputID), systemImage: "mic.fill") {
                        selectedDeviceName(settings.inputDeviceUID, in: devices.inputs)
                    }
                    SettingsRow("Speakers or headphones", subtitle: AudioPane.deviceSubtitle(for: settings.outputDeviceUID, in: devices.outputs, defaultID: devices.defaultOutputID), systemImage: "speaker.wave.2.fill") {
                        selectedDeviceName(settings.outputDeviceUID, in: devices.outputs)
                    }
                }
                TranslationStatusRow(source: setup.interviewLanguage, target: setup.nativeLanguage)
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
                    .disabled(model.isStarting || interview.status != .draft)
                }
            }
        }
        .frame(maxWidth: 520)
        .padding(24)
        .onAppear { devices = LobbyDevices() }
    }

    @ViewBuilder
    private func selectedDeviceName(_ uid: String?, in devices: [AudioDevice]) -> some View {
        if let name = devices.first(where: { $0.uid == uid })?.name {
            Text(name).foregroundStyle(.secondary)
        }
    }
}
