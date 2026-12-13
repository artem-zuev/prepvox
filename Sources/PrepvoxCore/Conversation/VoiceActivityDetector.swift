import Foundation

public struct VoiceActivityDetector: Sendable {
    private var sensitivity: Double
    private let calibrationDuration: TimeInterval
    private let hangover: TimeInterval
    private let minimumVoiceDuration: TimeInterval = 0.1
    private let thresholdFloor: Float = 0.005

    private var calibrationStart: TimeInterval?
    private var calibrationSum: Float = 0
    private var calibrationCount = 0
    private var noiseFloor: Float = 0
    public private(set) var threshold: Float?
    private var loudSince: TimeInterval?
    private var lastLoud: TimeInterval = 0
    private var speaking = false

    public init(sensitivity: Double, calibrationDuration: TimeInterval = 1.0, hangover: TimeInterval = 0.2) {
        self.sensitivity = min(max(sensitivity, 0), 1)
        self.calibrationDuration = calibrationDuration
        self.hangover = hangover
    }

    public mutating func setSensitivity(_ sensitivity: Double) {
        self.sensitivity = min(max(sensitivity, 0), 1)
        if threshold != nil { threshold = computedThreshold() }
    }

    public mutating func resetVoice() {
        speaking = false
        loudSince = nil
    }

    private func computedThreshold() -> Float {
        max(noiseFloor * Float(2 + 8 * (1 - sensitivity)), thresholdFloor)
    }

    public mutating func process(rms: Float, at time: TimeInterval) -> ListenerEvent? {
        let start = calibrationStart ?? time
        calibrationStart = start
        if threshold == nil {
            if time < start + calibrationDuration {
                calibrationSum += rms
                calibrationCount += 1
                return nil
            }
            noiseFloor = calibrationCount > 0 ? calibrationSum / Float(calibrationCount) : 0
            threshold = computedThreshold()
        }
        let loud = rms > (threshold ?? thresholdFloor)
        if speaking {
            if loud {
                lastLoud = time
            } else if time - lastLoud > hangover + 0.0001 {
                speaking = false
                loudSince = nil
                return .voiceStopped(at: lastLoud)
            }
            return nil
        }
        guard loud else {
            loudSince = nil
            return nil
        }
        let since = loudSince ?? time
        loudSince = since
        if time - since >= minimumVoiceDuration - 0.0001 {
            speaking = true
            lastLoud = time
            return .voiceStarted(at: since)
        }
        return nil
    }
}
