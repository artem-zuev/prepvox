import AVFoundation
import PrepvoxCore

@MainActor final class ElevenLabsSynthesizer: SpeechOutput {
    var onPhraseStarted: ((Int) -> Void)? {
        get { playback.onPhraseStarted }
        set { playback.onPhraseStarted = newValue }
    }
    var onFailure: ((Error) -> Void)?

    private var playback: PhrasePlayback!

    init(client: ElevenLabsClient, voiceId: String, player: PCMPlayer) {
        playback = PhrasePlayback(player: player) { [weak self] phrase, previous, emit, done in
            let speech = client.streamSpeech(text: phrase, voiceId: voiceId, previousText: previous)
            let task = Task.detached {
                do {
                    for try await chunk in speech {
                        if let buffer = Self.buffer(fromPCM16: chunk) { emit(buffer) }
                    }
                } catch {
                    if !Task.isCancelled { await self?.fail(error) }
                }
                done()
            }
            return { task.cancel() }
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

    private func fail(_ error: Error) {
        onFailure?(error)
    }

    private nonisolated static func buffer(fromPCM16 data: Data) -> AVAudioPCMBuffer? {
        let frames = data.count / 2
        guard frames > 0,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24_000, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(frames)
        data.withUnsafeBytes { raw in
            for frame in 0..<frames {
                samples[frame] = Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: frame * 2, as: Int16.self))) / 32_768
            }
        }
        return buffer
    }
}
