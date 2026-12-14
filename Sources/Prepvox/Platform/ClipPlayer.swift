import AVFoundation

@Observable @MainActor
final class ClipPlayer {
    private static let padding: TimeInterval = 0.3

    private(set) var playingTurnId: Int?
    private var player: AVAudioPlayer?
    private var stopTask: Task<Void, Never>?

    func play(turnId: Int, url: URL, from start: TimeInterval, to end: TimeInterval) {
        stop()
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.currentTime = max(start - Self.padding, 0)
        guard player.play() else { return }
        self.player = player
        playingTurnId = turnId
        let duration = end + Self.padding - player.currentTime
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(duration, 0)))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        stopTask?.cancel()
        stopTask = nil
        player?.stop()
        player = nil
        playingTurnId = nil
    }
}
