import Foundation

@MainActor public final class SwitchableSpeechOutput: SpeechOutput {
    public var onPhraseStarted: ((Int) -> Void)?
    private var current: any SpeechOutput
    private var offset = 0
    private var nextIndex = 0
    private var unstarted: [(phrase: String, index: Int)] = []

    public init(_ output: any SpeechOutput) {
        current = output
        attach()
    }

    public func enqueue(_ phrase: String) {
        guard !phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        unstarted.append((phrase, nextIndex))
        nextIndex += 1
        current.enqueue(phrase)
    }

    public func finish() async {
        var output: any SpeechOutput
        repeat {
            output = current
            await output.finish()
        } while output !== current
    }

    public func stop() {
        unstarted.removeAll()
        current.stop()
    }

    public func replace(with output: any SpeechOutput) {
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
