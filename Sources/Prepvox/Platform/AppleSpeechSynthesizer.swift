import AVFoundation
import PrepvoxCore

@MainActor final class AppleSpeechSynthesizer: SpeechOutput {
    let language: String
    var onPhraseStarted: ((Int) -> Void)?

    private struct Playback {
        let index: Int
        var scheduled = 0
        var played = 0
        var rendered = false
    }

    private let synthesizer = AVSpeechSynthesizer()
    private let player: PCMPlayer
    private let voice: AVSpeechSynthesisVoice?
    private var queued: [(text: String, index: Int)] = []
    private var playbacks: [Playback] = []
    private var renderGate: RenderGate?
    private var nextIndex = 0
    private var lastStartedIndex = -1
    private var generation = 0
    private var finishWaiters: [CheckedContinuation<Void, Never>] = []

    init(language: String, player: PCMPlayer) {
        self.language = language
        self.player = player
        voice = Self.bestVoice(for: language)
    }

    func enqueue(_ phrase: String) {
        guard !phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        queued.append((phrase, nextIndex))
        nextIndex += 1
        renderNextIfIdle()
    }

    func finish() async {
        guard !isIdle else { return }
        await withCheckedContinuation { finishWaiters.append($0) }
    }

    func stop() {
        generation += 1
        renderGate?.close()
        renderGate = nil
        synthesizer.stopSpeaking(at: .immediate)
        player.stop()
        queued.removeAll()
        playbacks.removeAll()
        resumeFinishWaiters()
    }

    private var isIdle: Bool { playbacks.isEmpty && queued.isEmpty }

    private func renderNextIfIdle() {
        guard renderGate == nil, !queued.isEmpty else { return }
        let (text, index) = queued.removeFirst()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        let gate = RenderGate(player: player)
        renderGate = gate
        playbacks.append(Playback(index: index))
        synthesizer.write(utterance, toBufferCallback: Self.bufferCallback(owner: self, gate: gate, index: index, generation: generation))
    }

    private func scheduled(_ index: Int, generation: Int) {
        update(index, generation: generation) { $0.scheduled += 1 }
    }

    private func played(_ index: Int, generation: Int) {
        update(index, generation: generation) { $0.played += 1 }
    }

    private func rendered(_ index: Int, generation: Int) {
        guard generation == self.generation else { return }
        renderGate = nil
        renderNextIfIdle()
        update(index, generation: generation) { $0.rendered = true }
    }

    private func update(_ index: Int, generation: Int, _ change: (inout Playback) -> Void) {
        guard generation == self.generation, let position = playbacks.firstIndex(where: { $0.index == index }) else { return }
        change(&playbacks[position])
        advance()
    }

    private func advance() {
        while let current = playbacks.first, current.rendered, current.played >= current.scheduled {
            playbacks.removeFirst()
            announce(current.index)
        }
        if let current = playbacks.first, current.scheduled > 0 {
            announce(current.index)
        }
        if isIdle { resumeFinishWaiters() }
    }

    private func announce(_ index: Int) {
        guard index > lastStartedIndex else { return }
        lastStartedIndex = index
        onPhraseStarted?(index)
    }

    private func resumeFinishWaiters() {
        let waiters = finishWaiters
        finishWaiters = []
        waiters.forEach { $0.resume() }
    }

    private nonisolated static func bufferCallback(
        owner: AppleSpeechSynthesizer, gate: RenderGate, index: Int, generation: Int
    ) -> @Sendable (AVAudioBuffer) -> Void {
        { [weak owner] buffer in
            guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0 else {
                Task { @MainActor in owner?.rendered(index, generation: generation) }
                return
            }
            Task { @MainActor in owner?.scheduled(index, generation: generation) }
            gate.play(buffer) {
                Task { @MainActor in owner?.played(index, generation: generation) }
            }
        }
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

private final class RenderGate: @unchecked Sendable {
    private let player: PCMPlayer
    private let lock = NSLock()
    private var isOpen = true

    init(player: PCMPlayer) {
        self.player = player
    }

    func close() {
        lock.withLock { isOpen = false }
    }

    func play(_ buffer: AVAudioPCMBuffer, completion: @escaping @Sendable () -> Void) {
        lock.withLock {
            guard isOpen else { return }
            player.play(buffer, completion: completion)
        }
    }
}
