import AVFoundation
import PrepvoxCore

private final class BufferRoute: @unchecked Sendable {
    private let lock = NSLock()
    private var recognizer: (any LiveRecognizer)?

    func set(_ recognizer: any LiveRecognizer) {
        lock.withLock { self.recognizer = recognizer }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock { recognizer }?.append(buffer)
    }
}

@MainActor private final class SessionRecognizer: RecognizerControl {
    private(set) var speech: any LiveRecognizer
    private(set) var voiceActive = false
    private var detector: VoiceActivityDetector
    private var listening = false
    private let route = BufferRoute()

    init(speech: any LiveRecognizer, sensitivity: Double) {
        self.speech = speech
        detector = VoiceActivityDetector(sensitivity: sensitivity)
        route.set(speech)
    }

    nonisolated func append(_ buffer: AVAudioPCMBuffer) {
        route.append(buffer)
    }

    func replace(with recognizer: any LiveRecognizer) {
        speech = recognizer
        route.set(recognizer)
        recognizer.setListening(listening)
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
        self.listening = listening
        speech.setListening(listening)
        guard listening else { return }
        detector.resetVoice()
        voiceActive = false
    }
}

@MainActor private final class SwitchableSpeechOutput: SpeechOutput {
    var onPhraseStarted: ((Int) -> Void)?
    private var current: any SpeechOutput
    private var offset = 0
    private var nextIndex = 0
    private var unstarted: [(phrase: String, index: Int)] = []

    init(_ output: any SpeechOutput) {
        current = output
        attach()
    }

    func enqueue(_ phrase: String) {
        guard !phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        unstarted.append((phrase, nextIndex))
        nextIndex += 1
        current.enqueue(phrase)
    }

    func finish() async {
        var output: any SpeechOutput
        repeat {
            output = current
            await output.finish()
        } while output !== current
    }

    func stop() {
        unstarted.removeAll()
        current.stop()
    }

    func replace(with output: any SpeechOutput) {
        current.stop()
        current = output
        offset = unstarted.first?.index ?? nextIndex
        attach()
        unstarted.forEach { output.enqueue($0.phrase) }
    }

    private func attach() {
        let offset = offset
        current.onPhraseStarted = { [weak self] in self?.started(offset + $0) }
    }

    private func started(_ index: Int) {
        unstarted.removeAll { $0.index <= index }
        onPhraseStarted?(index)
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
    private(set) var fallbackWarning: String?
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
    private var speechOutput: SwitchableSpeechOutput?
    private var player: PCMPlayer?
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
            stage = .failed(ClaudeErrorMessage.text(for: error))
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
        let elevenLabs = Keychain.get(Keychain.elevenLabsAccount).map { ElevenLabsClient(apiKey: $0) }
        let speech: any LiveRecognizer = if let elevenLabs {
            ElevenLabsRecognizer(client: elevenLabs, language: setup.interviewLanguage)
        } else {
            AppleSpeechRecognizer(locale: Locale(identifier: setup.interviewLanguage))
        }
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
        let listener = SessionRecognizer(speech: speech, sensitivity: settings.vadSensitivity)
        do {
            try microphone.start(
                deviceUID: settings.inputDeviceUID,
                onBuffer: { listener.append($0) },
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
        let player = PCMPlayer()
        player.setOutputDevice(uid: settings.outputDeviceUID)
        let speechOutput: SwitchableSpeechOutput
        if let elevenLabs {
            let synthesizer = ElevenLabsSynthesizer(client: elevenLabs, voiceId: settings.elevenLabsVoiceId ?? ElevenLabsClient.defaultVoiceId, player: player)
            synthesizer.onFailure = { [weak self] _ in self?.fallBackToApple() }
            speechOutput = SwitchableSpeechOutput(synthesizer)
        } else {
            speechOutput = SwitchableSpeechOutput(AppleSpeechSynthesizer(language: setup.interviewLanguage, player: player))
        }
        let controller = TurnController(
            history: ConversationHistory(openingLine: plan.openingLine),
            openingLine: plan.openingLine,
            clock: InterviewClock(plan: plan, durationMinutes: setup.durationMinutes),
            llm: ClaudeInterviewer(
                client: ClaudeClient(apiKey: key),
                model: settings.interviewModel,
                system: Prompts.interviewSystem(basePrompt: settings.interviewerPrompt, setup: setup, plan: plan)
            ),
            speech: speechOutput,
            recognizer: listener,
            silenceToPrefetch: settings.silenceToPrefetch,
            silenceToCommit: settings.silenceToCommit,
            now: { ProcessInfo.processInfo.systemUptime - startUptime }
        )

        self.listener = listener
        self.speechOutput = speechOutput
        self.player = player
        self.controller = controller
        self.startUptime = startUptime
        silenceToCommit = settings.silenceToCommit
        listen(to: events, from: speech)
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

    private func listen(to events: AsyncStream<ListenerEvent>, from recognizer: any LiveRecognizer) {
        eventsTask = Task { [weak self] in
            for await event in events {
                self?.controller?.handle(event)
            }
            guard let self, self.stage == .running, let failure = recognizer.failure else { return }
            if recognizer is ElevenLabsRecognizer {
                fallBackToApple()
            } else {
                recognitionError = String(localized: "Speech recognition stopped: \(failure.localizedDescription)")
            }
        }
    }

    private func fallBackToApple() {
        guard stage == .running, fallbackWarning == nil, let listener, let speechOutput, let player,
              let language = interview?.setup.interviewLanguage else { return }
        fallbackWarning = String(localized: "ElevenLabs is unavailable — switched to the Mac's voice and speech recognition")
        speechOutput.replace(with: AppleSpeechSynthesizer(language: language, player: player))
        let failed = listener.speech
        let apple = AppleSpeechRecognizer(locale: Locale(identifier: language))
        Task { [weak self] in
            do {
                try await apple.prepare()
                let events = try await apple.start()
                guard let self, self.stage == .running else {
                    await apple.stop()
                    return
                }
                listener.replace(with: apple)
                listen(to: events, from: apple)
            } catch {
                if let self, self.stage == .running {
                    recognitionError = String(localized: "Speech recognition stopped: \(error.localizedDescription)")
                }
            }
            await failed.stop()
        }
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
            if appState.interviews.first(where: { $0.id == interviewId })?.report == nil {
                appState.generateReport(for: interviewId)
            }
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
}
