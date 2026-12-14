import Foundation
import PrepvoxCore

@MainActor private final class SessionRecognizer: RecognizerControl {
    let speech: AppleSpeechRecognizer
    private(set) var voiceActive = false
    private var detector: VoiceActivityDetector

    init(speech: AppleSpeechRecognizer, sensitivity: Double) {
        self.speech = speech
        detector = VoiceActivityDetector(sensitivity: sensitivity)
    }

    func detectVoice(rms: Float, at time: TimeInterval) -> ListenerEvent? {
        let event = detector.process(rms: rms, at: time)
        switch event {
        case .voiceStarted: voiceActive = true
        case .voiceStopped: voiceActive = false
        default: break
        }
        return event
    }

    func commitSegment() {
        speech.commitSegment()
    }

    func setListening(_ listening: Bool) {
        speech.setListening(listening)
        guard listening else { return }
        detector.resetVoice()
        voiceActive = false
    }
}

@Observable @MainActor
final class SessionModel {
    enum Phase: Equatable {
        case preparing
        case missing
        case failed(String)
        case lobby
        case blocked
        case running
        case finished
    }

    var phase: Phase {
        if stage == .lobby, let active = appState.activeSessionID, active != interviewId { return .blocked }
        return stage
    }

    private(set) var interview: Interview?
    private(set) var controller: TurnController?
    private(set) var isStarting = false
    private(set) var lobbyError: String?
    private(set) var microphoneDenied = false
    private(set) var level = 0.0
    private(set) var voiceActive = false
    private(set) var elapsedSeconds = 0
    private(set) var silenceToCommit: TimeInterval = 0
    private(set) var microphoneWarning: String?
    private(set) var recognitionError: String?
    private(set) var saveError: String?
    private(set) var translations: [String: String] = [:]
    private(set) var translationAvailable = false
    var transcriptMode: TranscriptMode {
        didSet { appState.settings.transcriptMode = transcriptMode }
    }

    var interviewLanguageCode: String { languageCode(interview?.setup.interviewLanguage) }
    var nativeLanguageCode: String { languageCode(interview?.setup.nativeLanguage) }

    private var stage: Phase = .preparing
    private let interviewId: UUID
    private let appState: AppState
    private let microphone = Microphone()
    private var listener: SessionRecognizer?
    private var startUptime: TimeInterval = 0
    private var savedTurns: [Turn] = []
    private var tickTask: Task<Void, Never>?
    private var eventsTask: Task<Void, Never>?
    private var closed = false
    private var translator: AppleTranslator?
    private var translating: Set<String> = []
    private var untranslatable: Set<String> = []

    init(interviewId: UUID, appState: AppState) {
        self.interviewId = interviewId
        self.appState = appState
        transcriptMode = appState.settings.transcriptMode
    }

    func prepare() async {
        guard controller == nil else { return }
        stage = .preparing
        guard var interview = appState.interviews.first(where: { $0.id == interviewId }) else {
            stage = .missing
            return
        }
        if interview.plan != nil {
            self.interview = interview
            stage = .lobby
            return
        }
        guard let key = Keychain.get(Keychain.anthropicAccount), !key.isEmpty else {
            stage = .failed(String(localized: "Add your Anthropic API key in Settings"))
            return
        }
        do {
            let plan = try await PlanGenerator(client: ClaudeClient(apiKey: key))
                .makePlan(setup: interview.setup, settings: appState.settings)
            interview.plan = plan
            try appState.save(interview)
            self.interview = interview
            stage = .lobby
        } catch {
            if Task.isCancelled { return }
            stage = .failed(message(for: error))
        }
    }

    func begin() async {
        guard phase == .lobby, !isStarting, interview?.status == .draft,
              let setup = interview?.setup, let plan = interview?.plan else { return }
        appState.activeSessionID = interviewId
        isStarting = true
        defer { isStarting = false }
        lobbyError = nil
        microphoneDenied = false
        let settings = appState.settings
        translator = await AppleTranslator(source: setup.interviewLanguage, target: setup.nativeLanguage)
        translationAvailable = translator != nil
        guard let key = Keychain.get(Keychain.anthropicAccount), !key.isEmpty else {
            abandonStart(String(localized: "Add your Anthropic API key in Settings"))
            return
        }
        guard await Microphone.requestPermission() else {
            microphoneDenied = true
            abandonStart(String(localized: "Microphone access is denied"))
            return
        }
        guard isStillStarting else { return }
        let speech = AppleSpeechRecognizer(locale: Locale(identifier: setup.interviewLanguage))
        let events: AsyncStream<ListenerEvent>
        do {
            try await speech.prepare()
            guard isStillStarting else { return }
            events = try await speech.start()
        } catch {
            abandonStart(error.localizedDescription)
            return
        }
        guard isStillStarting else {
            await speech.stop()
            return
        }
        microphone.onConfigurationChange = { [weak self] error in
            let message = error?.localizedDescription
            Task { @MainActor in self?.microphoneChanged(message) }
        }
        do {
            try microphone.start(
                deviceUID: settings.inputDeviceUID,
                onBuffer: { speech.append($0) },
                onLevel: { [weak self] rms in
                    let time = ProcessInfo.processInfo.systemUptime
                    Task { @MainActor in self?.handleLevel(rms, at: time) }
                }
            )
            try microphone.startRecording(to: appState.storage.sessionAudioURL(interviewId: interviewId))
        } catch {
            microphone.stop()
            await speech.stop()
            abandonStart(error.localizedDescription)
            return
        }

        let startUptime = ProcessInfo.processInfo.systemUptime
        let listener = SessionRecognizer(speech: speech, sensitivity: settings.vadSensitivity)
        let player = PCMPlayer()
        player.setOutputDevice(uid: settings.outputDeviceUID)
        let controller = TurnController(
            history: ConversationHistory(openingLine: plan.openingLine),
            openingLine: plan.openingLine,
            clock: InterviewClock(plan: plan, durationMinutes: setup.durationMinutes),
            llm: ClaudeInterviewer(
                client: ClaudeClient(apiKey: key),
                model: settings.interviewModel,
                system: Prompts.interviewSystem(basePrompt: settings.interviewerPrompt, setup: setup, plan: plan)
            ),
            speech: AppleSpeechSynthesizer(language: setup.interviewLanguage, player: player),
            recognizer: listener,
            silenceToPrefetch: settings.silenceToPrefetch,
            silenceToCommit: settings.silenceToCommit,
            now: { ProcessInfo.processInfo.systemUptime - startUptime }
        )

        self.listener = listener
        self.controller = controller
        self.startUptime = startUptime
        silenceToCommit = settings.silenceToCommit
        eventsTask = Task { [weak self] in
            for await event in events {
                self?.controller?.handle(event)
            }
            guard let self, self.stage == .running, let failure = speech.failure else { return }
            recognitionError = String(localized: "Speech recognition stopped: \(failure.localizedDescription)")
        }
        interview?.status = .inProgress
        stage = .running
        controller.start()
        save()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, !Task.isCancelled else { return }
                tick()
            }
        }
    }

    func end() {
        finish(as: .finished)
    }

    func close() {
        guard !closed else { return }
        closed = true
        finish(as: .interrupted)
        if appState.activeSessionID == interviewId { appState.activeSessionID = nil }
    }

    private var isStillStarting: Bool {
        !closed && appState.activeSessionID == interviewId
    }

    private func abandonStart(_ message: String) {
        guard isStillStarting else { return }
        lobbyError = message
        appState.activeSessionID = nil
    }

    private func tick() {
        guard stage == .running, let controller else { return }
        controller.tick()
        let seconds = Int(ProcessInfo.processInfo.systemUptime - startUptime)
        if seconds != elapsedSeconds { elapsedSeconds = seconds }
        requestTranslations(of: controller.turns.map(\.text) + [controller.currentPhrase])
        if controller.turns != savedTurns { save() }
        if controller.state == .finished { finish(as: .finished) }
    }

    private func requestTranslations(of texts: [String]) {
        guard let translator else { return }
        for text in texts where !text.isEmpty && translations[text] == nil && !translating.contains(text) && !untranslatable.contains(text) {
            translating.insert(text)
            Task { [weak self] in
                let translated = await translator.translate(text)
                guard let self else { return }
                translating.remove(text)
                guard let translated else {
                    untranslatable.insert(text)
                    return
                }
                translations[text] = translated
                save()
            }
        }
    }

    private func languageCode(_ identifier: String?) -> String {
        guard let identifier else { return "" }
        return Locale(identifier: identifier).language.languageCode?.identifier.uppercased() ?? identifier.uppercased()
    }

    private func handleLevel(_ rms: Float, at uptime: TimeInterval) {
        guard stage == .running, let listener, let controller else { return }
        level = LevelMeter.scale(rms)
        if let event = listener.detectVoice(rms: rms, at: uptime - startUptime) {
            controller.handle(event)
        }
        voiceActive = listener.voiceActive
    }

    private func microphoneChanged(_ error: String?) {
        guard stage == .running else { return }
        if let error {
            microphoneWarning = error
        } else if let uid = appState.settings.inputDeviceUID, AudioDevices.deviceID(uid: uid) == nil {
            microphoneWarning = String(localized: "Microphone disconnected — switched to the system default")
        } else {
            microphoneWarning = nil
        }
    }

    private func finish(as status: InterviewStatus) {
        guard stage == .running, let controller, let listener else { return }
        let finalStatus: InterviewStatus = controller.state == .finished ? .finished : status
        controller.endInterview()
        tickTask?.cancel()
        tickTask = nil
        microphone.stop()
        elapsedSeconds = Int(ProcessInfo.processInfo.systemUptime - startUptime)
        level = 0
        voiceActive = false
        stage = .finished
        interview?.status = finalStatus
        save()
        appState.activeSessionID = nil
        let events = eventsTask
        Task {
            await listener.speech.stop()
            await events?.value
            save()
        }
    }

    private func save() {
        guard var interview, let controller else { return }
        interview.turns = controller.turns.map { turn in
            var turn = turn
            turn.translation = translations[turn.text]
            if turn.speaker == .candidate, turn.audioFile == nil { turn.audioFile = Storage.sessionAudioFile }
            return turn
        }
        savedTurns = controller.turns
        self.interview = interview
        do {
            try appState.save(interview)
            saveError = nil
        } catch {
            saveError = String(localized: "Could not save the interview: \(error.localizedDescription)")
        }
    }

    private func apiErrorMessage(status: Int, body: String) -> String {
        struct Envelope: Decodable {
            struct Detail: Decodable { let message: String }
            let error: Detail
        }
        let base = String(localized: "Claude API error (HTTP \(status))")
        guard let detail = try? JSONDecoder().decode(Envelope.self, from: Data(body.utf8)) else { return base }
        return "\(base): \(detail.error.message)"
    }

    private func message(for error: Error) -> String {
        switch error as? ClaudeError {
        case .http(401, _): String(localized: "Invalid Anthropic API key")
        case .http(let status, let body): apiErrorMessage(status: status, body: body)
        case .refusal: String(localized: "Claude declined to prepare this interview")
        case .decoding: String(localized: "Unexpected response from Claude")
        case .stream(let message): String(localized: "Claude stream error: \(message)")
        default: error.localizedDescription
        }
    }
}
