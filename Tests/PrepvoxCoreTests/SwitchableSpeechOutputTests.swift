import Testing
@testable import PrepvoxCore

@MainActor @Suite final class SwitchableSpeechOutputTests {
    private let first = FakeSpeech()
    private let second = FakeSpeech()
    private let output: SwitchableSpeechOutput
    private var started: [Int] = []
    private var finished = false

    init() {
        output = SwitchableSpeechOutput(first)
        output.onPhraseStarted = { [unowned self] in started.append($0) }
    }

    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    @Test func forwardsToCurrentOutput() {
        output.enqueue("A.")
        output.enqueue("  ")
        first.startPhrase(0)
        output.stop()
        #expect(first.enqueued == ["A."])
        #expect(first.stops == 1)
        #expect(started == [0])
    }

    @Test func replaceReplaysUnstartedPhrasesWithContinuousIndices() {
        ["A.", "B.", "C."].forEach(output.enqueue)
        first.startPhrase(0)
        output.replace(with: second)
        #expect(first.stops == 1)
        #expect(second.enqueued == ["B.", "C."])
        second.startPhrase(0)
        second.startPhrase(1)
        output.enqueue("D.")
        second.startPhrase(2)
        #expect(second.enqueued == ["B.", "C.", "D."])
        #expect(started == [0, 1, 2, 3])
    }

    @Test func replaceAfterStopReplaysNothing() {
        ["A.", "B."].forEach(output.enqueue)
        output.stop()
        output.replace(with: second)
        output.enqueue("C.")
        second.startPhrase(0)
        #expect(second.enqueued == ["C."])
        #expect(started == [2])
    }

    @Test func pendingFinishWaitsForReplacement() async {
        output.enqueue("A.")
        let waiter = Task { [unowned self] in
            await output.finish()
            finished = true
        }
        await settle()
        output.replace(with: second)
        await settle()
        #expect(!finished)
        second.completeAll()
        await waiter.value
        #expect(finished)
    }

    @Test func stopEndsPendingFinish() async {
        output.enqueue("A.")
        let waiter = Task { [unowned self] in
            await output.finish()
            finished = true
        }
        await settle()
        output.stop()
        await waiter.value
        #expect(finished)
    }
}
