import AVFoundation
import PrepvoxCore

@MainActor final class AppleSpeechSynthesizer: NSObject, SpeechOutput, AVSpeechSynthesizerDelegate {
    let language: String
    var onPhraseStarted: ((Int) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let voice: AVSpeechSynthesisVoice?
    private var pending: [ObjectIdentifier: (utterance: AVSpeechUtterance, index: Int)] = [:]
    private var nextIndex = 0
    private var finishWaiters: [CheckedContinuation<Void, Never>] = []

    init(language: String) {
        self.language = language
        voice = Self.bestVoice(for: language)
        super.init()
        synthesizer.delegate = self
    }

    func enqueue(_ phrase: String) {
        guard !phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let utterance = AVSpeechUtterance(string: phrase)
        utterance.voice = voice
        pending[ObjectIdentifier(utterance)] = (utterance, nextIndex)
        nextIndex += 1
        synthesizer.speak(utterance)
    }

    func finish() async {
        guard !pending.isEmpty else { return }
        await withCheckedContinuation { finishWaiters.append($0) }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        pending.removeAll()
        resumeFinishWaiters()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.started(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.ended(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.ended(id) }
    }

    private func started(_ id: ObjectIdentifier) {
        guard let index = pending[id]?.index else { return }
        onPhraseStarted?(index)
    }

    private func ended(_ id: ObjectIdentifier) {
        guard pending.removeValue(forKey: id) != nil, pending.isEmpty else { return }
        resumeFinishWaiters()
    }

    private func resumeFinishWaiters() {
        let waiters = finishWaiters
        finishWaiters = []
        waiters.forEach { $0.resume() }
    }

    private static func bestVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        let exact = voices.filter { $0.language == language }
        let prefix = String(language.prefix { $0 != "-" }) + "-"
        let candidates = exact.isEmpty ? voices.filter { $0.language.hasPrefix(prefix) } : exact
        return candidates.filter { $0.quality != .default }.max { $0.quality.rawValue < $1.quality.rawValue }
            ?? AVSpeechSynthesisVoice(language: language)
    }
}
