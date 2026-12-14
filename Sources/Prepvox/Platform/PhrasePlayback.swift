import AVFoundation

@MainActor final class PhrasePlayback {
    typealias Renderer = @MainActor (
        _ phrase: String,
        _ previous: String?,
        _ emit: @escaping @Sendable (AVAudioPCMBuffer) -> Void,
        _ done: @escaping @Sendable () -> Void
    ) -> () -> Void

    var onPhraseStarted: ((Int) -> Void)?

    private struct Playback {
        let index: Int
        var scheduled = 0
        var played = 0
        var rendered = false
    }

    private let player: PCMPlayer
    private let render: Renderer
    private var queued: [(text: String, index: Int)] = []
    private var playbacks: [Playback] = []
    private var rendering: (gate: RenderGate, cancel: () -> Void)?
    private var previousPhrase: String?
    private var nextIndex = 0
    private var lastStartedIndex = -1
    private var generation = 0
    private var finishWaiters: [CheckedContinuation<Void, Never>] = []

    init(player: PCMPlayer, render: @escaping Renderer) {
        self.player = player
        self.render = render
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
        rendering?.gate.close()
        rendering?.cancel()
        rendering = nil
        previousPhrase = nil
        player.stop()
        queued.removeAll()
        playbacks.removeAll()
        resumeFinishWaiters()
    }

    private var isIdle: Bool { playbacks.isEmpty && queued.isEmpty }

    private func renderNextIfIdle() {
        guard rendering == nil, !queued.isEmpty else { return }
        let (text, index) = queued.removeFirst()
        let gate = RenderGate(player: player)
        playbacks.append(Playback(index: index))
        let callbacks = Self.callbacks(owner: self, gate: gate, index: index, generation: generation)
        let previous = previousPhrase
        previousPhrase = text
        rendering = (gate, render(text, previous, callbacks.emit, callbacks.done))
    }

    private func scheduled(_ index: Int, generation: Int) {
        update(index, generation: generation) { $0.scheduled += 1 }
    }

    private func played(_ index: Int, generation: Int) {
        update(index, generation: generation) { $0.played += 1 }
    }

    private func rendered(_ index: Int, generation: Int) {
        guard generation == self.generation else { return }
        rendering = nil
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

    private nonisolated static func callbacks(
        owner: PhrasePlayback, gate: RenderGate, index: Int, generation: Int
    ) -> (emit: @Sendable (AVAudioPCMBuffer) -> Void, done: @Sendable () -> Void) {
        let emit: @Sendable (AVAudioPCMBuffer) -> Void = { [weak owner] buffer in
            Task { @MainActor in owner?.scheduled(index, generation: generation) }
            gate.play(buffer) {
                Task { @MainActor in owner?.played(index, generation: generation) }
            }
        }
        let done: @Sendable () -> Void = { [weak owner] in
            Task { @MainActor in owner?.rendered(index, generation: generation) }
        }
        return (emit, done)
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
