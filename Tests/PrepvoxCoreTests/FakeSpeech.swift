@testable import PrepvoxCore

@MainActor final class FakeSpeech: SpeechOutput {
    var onPhraseStarted: ((Int) -> Void)?
    private(set) var enqueued: [String] = []
    private(set) var stops = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var pending = false

    func enqueue(_ phrase: String) {
        enqueued.append(phrase)
        pending = true
    }
    func finish() async {
        guard pending else { return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func stop() {
        stops += 1
        completeAll()
    }
    func startPhrase(_ global: Int) { onPhraseStarted?(global) }
    func completeAll() {
        pending = false
        let resumed = waiters
        waiters = []
        resumed.forEach { $0.resume() }
    }
}
