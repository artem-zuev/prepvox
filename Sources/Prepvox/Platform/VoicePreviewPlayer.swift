import AVFoundation
import PrepvoxCore

@Observable @MainActor
final class VoicePreviewPlayer {
    private(set) var playingVoiceId: String?
    private(set) var errorMessage: String?
    private var player: AVAudioPlayer?
    private var task: Task<Void, Never>?

    func play(voiceId: String, url: URL, outputDeviceUID: String?) {
        stop()
        errorMessage = nil
        playingVoiceId = voiceId
        task = Task {
            do {
                let (data, _) = try await URLSession.uncached.data(from: url)
                try Task.checkCancellation()
                let player = try AVAudioPlayer(data: data)
                if let outputDeviceUID, AudioDevices.deviceID(uid: outputDeviceUID) != nil {
                    player.currentDevice = outputDeviceUID
                }
                player.play()
                self.player = player
                try await Task.sleep(for: .seconds(player.duration))
                stop()
            } catch {
                guard !Task.isCancelled else { return }
                stop()
                errorMessage = String(localized: "Couldn't play the sample: \(error.localizedDescription)")
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        player?.stop()
        player = nil
        playingVoiceId = nil
    }
}
