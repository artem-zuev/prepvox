import AVFoundation
import PrepvoxCore

@MainActor final class AppleSpeechSynthesizer: SpeechOutput {
    let language: String
    var onPhraseStarted: ((Int) -> Void)? {
        get { playback.onPhraseStarted }
        set { playback.onPhraseStarted = newValue }
    }

    private let playback: PhrasePlayback

    init(language: String, player: PCMPlayer) {
        self.language = language
        let synthesizer = AVSpeechSynthesizer()
        let voice = Self.bestVoice(for: language)
        playback = PhrasePlayback(player: player) { phrase, _, emit, done in
            let utterance = AVSpeechUtterance(string: phrase)
            utterance.voice = voice
            synthesizer.write(utterance, toBufferCallback: Self.bufferCallback(emit: emit, done: done))
            return { synthesizer.stopSpeaking(at: .immediate) }
        }
    }

    func enqueue(_ phrase: String) {
        playback.enqueue(phrase)
    }

    func finish() async {
        await playback.finish()
    }

    func stop() {
        playback.stop()
    }

    private nonisolated static func bufferCallback(
        emit: @escaping @Sendable (AVAudioPCMBuffer) -> Void, done: @escaping @Sendable () -> Void
    ) -> @Sendable (AVAudioBuffer) -> Void {
        { buffer in
            guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0 else {
                done()
                return
            }
            emit(buffer)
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
