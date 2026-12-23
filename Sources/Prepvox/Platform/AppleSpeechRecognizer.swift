import AVFoundation
import Speech
import PrepvoxCore

struct SpeechRecognitionError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}

struct UnsupportedSpeechLanguageError: LocalizedError {
    let language: String

    init(locale: Locale) {
        language = Locale(identifier: "en").localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }

    var errorDescription: String? {
        String(localized: "Speech recognition on this Mac does not support \(language). Add an ElevenLabs API key in Settings → ElevenLabs to practice in this language.")
    }
}

@MainActor protocol LiveRecognizer: RecognizerControl, Sendable {
    var failure: (any Error)? { get }
    func prepare() async throws
    func start() async throws -> AsyncStream<ListenerEvent>
    nonisolated func append(_ buffer: AVAudioPCMBuffer)
    func stop() async
}

@MainActor final class AppleSpeechRecognizer: LiveRecognizer {
    private(set) var failure: (any Error)?
    private let locale: Locale
    private let feed = AnalyzerFeed()
    private var supportedLocale: Locale?
    private var analyzer: SpeechAnalyzer?
    private var resultsTask: Task<Void, Never>?

    init(locale: Locale) {
        self.locale = locale
    }

    func prepare() async throws {
        guard await Self.requestAuthorization() == .authorized else {
            throw SpeechRecognitionError(String(localized: "Speech recognition access is denied. Allow it in System Settings > Privacy & Security > Speech Recognition."))
        }
        guard let supportedLocale = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw UnsupportedSpeechLanguageError(locale: locale)
        }
        let transcriber = Self.makeTranscriber(locale: supportedLocale)
        if await AssetInventory.status(forModules: [transcriber]) < .installed {
            try await AssetInventory.assetInstallationRequest(supporting: [transcriber])?.downloadAndInstall()
        }
        self.supportedLocale = supportedLocale
    }

    func start() async throws -> AsyncStream<ListenerEvent> {
        await stop()
        guard let supportedLocale else { throw SpeechRecognitionError(String(localized: "Speech recognizer is not prepared")) }
        let transcriber = Self.makeTranscriber(locale: supportedLocale)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw SpeechRecognitionError(String(localized: "No audio format is compatible with speech recognition"))
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let (input, inputContinuation) = AsyncStream<AnalyzerInput>.makeStream()
        let (output, outputContinuation) = AsyncStream<ListenerEvent>.makeStream()
        feed.open(format: format, continuation: inputContinuation)
        failure = nil
        self.analyzer = analyzer
        resultsTask = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    outputContinuation.yield(Self.event(for: result))
                }
            } catch {
                self?.failure = error
            }
            outputContinuation.finish()
        }
        do {
            try await analyzer.start(inputSequence: input)
        } catch {
            self.analyzer = nil
            resultsTask?.cancel()
            resultsTask = nil
            feed.close()
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return output
    }

    nonisolated func append(_ buffer: AVAudioPCMBuffer) {
        feed.append(buffer)
    }

    func commitSegment() {
        guard let analyzer else { return }
        Task { try? await analyzer.finalize(through: nil) }
    }

    func setListening(_ listening: Bool) {
        feed.setListening(listening)
    }

    func stop() async {
        let analyzer = self.analyzer
        let resultsTask = self.resultsTask
        self.analyzer = nil
        self.resultsTask = nil
        feed.close()
        do {
            try await analyzer?.finalizeAndFinishThroughEndOfInput()
        } catch {
            await analyzer?.cancelAndFinishNow()
        }
        await resultsTask?.value
    }

    static func supports(_ locale: Locale) async -> Bool {
        await SpeechTranscriber.supportedLocale(equivalentTo: locale) != nil
    }

    private static func makeTranscriber(locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: [.audioTimeRange, .transcriptionConfidence]
        )
    }

    private nonisolated static func requestAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    private static func event(for result: SpeechTranscriber.Result) -> ListenerEvent {
        let text = String(result.text.characters)
        guard result.isFinal else { return .partial(text) }
        let words = result.text.runs.compactMap { run -> TimedWord? in
            guard let range = run.audioTimeRange else { return nil }
            let word = String(result.text[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty else { return nil }
            return TimedWord(
                text: word,
                start: CMTimeGetSeconds(range.start),
                end: CMTimeGetSeconds(range.end),
                confidence: run.transcriptionConfidence
            )
        }
        return .final(text, words: words)
    }
}

private final class AnalyzerFeed: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: AsyncStream<AnalyzerInput>.Continuation?
    private var format: AVAudioFormat?
    private var converter: AVAudioConverter?
    private var listening = false

    func open(format: AVAudioFormat, continuation: AsyncStream<AnalyzerInput>.Continuation) {
        lock.withLock {
            self.format = format
            self.continuation = continuation
            converter = nil
        }
    }

    func close() {
        lock.withLock {
            continuation?.finish()
            continuation = nil
            converter = nil
            listening = false
        }
    }

    func setListening(_ listening: Bool) {
        lock.withLock { self.listening = listening }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard listening, let continuation, let format, let converted = convert(buffer, to: format) else { return }
            continuation.yield(AnalyzerInput(buffer: converted))
        }
    }

    private func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
        }
        return converter?.convert(buffer)
    }
}

extension AVAudioConverter {
    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up))
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var pendingInput: AVAudioPCMBuffer? = buffer
        var error: NSError?
        let status = convert(to: output, error: &error) { _, inputStatus in
            guard let input = pendingInput else {
                inputStatus.pointee = .noDataNow
                return nil
            }
            pendingInput = nil
            inputStatus.pointee = .haveData
            return input
        }
        guard status != .error, output.frameLength > 0 else { return nil }
        return output
    }
}
