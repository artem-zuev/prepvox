import Foundation
import Testing
@testable import PrepvoxCore

private func isClose(_ event: ListenerEvent, started: Double? = nil, stopped: Double? = nil) -> Bool {
    switch event {
    case .voiceStarted(let t): return started.map { abs(t - $0) < 0.001 } ?? false
    case .voiceStopped(let t): return stopped.map { abs(t - $0) < 0.001 } ?? false
    default: return false
    }
}

@Suite struct VoiceActivityDetectorTests {
    @Test func noEventsDuringCalibration() {
        var detector = VoiceActivityDetector(sensitivity: 0.5)
        for step in 0..<20 {
            #expect(detector.process(rms: 0.5, at: Double(step) * 0.05) == nil)
        }
    }

    @Test func startsAfterLoudFrames() {
        var detector = VoiceActivityDetector(sensitivity: 0.5)
        var emitted: [(Double, ListenerEvent)] = []
        for step in 0...30 {
            let time = Double(step) * 0.05
            let rms: Float = time < 1.0 - 0.0001 ? 0.01 : 0.2
            if let event = detector.process(rms: rms, at: time) { emitted.append((time, event)) }
        }
        #expect(emitted.count == 1)
        #expect(isClose(emitted[0].1, started: 1.0))
        #expect(abs(emitted[0].0 - 1.1) < 0.001)
    }

    @Test func stopsAfterHangoverWithLastVoiceTime() {
        var detector = VoiceActivityDetector(sensitivity: 0.5)
        var emitted: [(Double, ListenerEvent)] = []
        for step in 0...60 {
            let time = Double(step) * 0.05
            let loud = time >= 1.0 - 0.0001 && time <= 2.0 + 0.0001
            if let event = detector.process(rms: loud ? 0.2 : 0.01, at: time) { emitted.append((time, event)) }
        }
        #expect(emitted.count == 2)
        #expect(isClose(emitted[1].1, stopped: 2.0))
        #expect(abs(emitted[1].0 - 2.25) < 0.001)
    }

    @Test func ignoresShortClick() {
        var detector = VoiceActivityDetector(sensitivity: 0.5)
        for step in 0...60 {
            let time = Double(step) * 0.05
            let rms: Float = step == 30 ? 0.5 : 0.01
            #expect(detector.process(rms: rms, at: time) == nil)
        }
    }

    @Test func thresholdHasFloor() {
        func events(rms: Float) -> [ListenerEvent] {
            var detector = VoiceActivityDetector(sensitivity: 0.5)
            var result: [ListenerEvent] = []
            for step in 0...60 {
                let time = Double(step) * 0.05
                if let event = detector.process(rms: time < 1.0 - 0.0001 ? 0 : rms, at: time) { result.append(event) }
            }
            return result
        }
        #expect(events(rms: 0.004).isEmpty)
        #expect(events(rms: 0.02).count == 1)
    }

    @Test func higherSensitivityDetectsQuieterSpeech() {
        func started(sensitivity: Double) -> Bool {
            var detector = VoiceActivityDetector(sensitivity: sensitivity)
            for step in 0...60 {
                let time = Double(step) * 0.05
                if detector.process(rms: time < 1.0 - 0.0001 ? 0.01 : 0.04, at: time) != nil { return true }
            }
            return false
        }
        #expect(started(sensitivity: 1.0))
        #expect(!started(sensitivity: 0.5))
    }

    @Test func exposesThresholdAfterCalibration() throws {
        var detector = VoiceActivityDetector(sensitivity: 0.5)
        for step in 0..<20 {
            _ = detector.process(rms: 0.01, at: Double(step) * 0.05)
            #expect(detector.threshold == nil)
        }
        _ = detector.process(rms: 0.01, at: 1.0)
        let threshold = try #require(detector.threshold)
        #expect(abs(threshold - 0.06) < 0.0001)
    }

    @Test func sensitivityChangeRecomputesThreshold() throws {
        var detector = VoiceActivityDetector(sensitivity: 0.5)
        for step in 0..<20 {
            _ = detector.process(rms: 0.01, at: Double(step) * 0.05)
        }
        _ = detector.process(rms: 0.01, at: 1.0)
        #expect(abs(try #require(detector.threshold) - 0.06) < 0.0001)
        detector.setSensitivity(1.0)
        #expect(abs(try #require(detector.threshold) - 0.02) < 0.0001)

        var early = VoiceActivityDetector(sensitivity: 0.5)
        for step in 0..<10 {
            _ = early.process(rms: 0.01, at: Double(step) * 0.05)
        }
        early.setSensitivity(1.0)
        #expect(early.threshold == nil)
        for step in 10..<20 {
            _ = early.process(rms: 0.01, at: Double(step) * 0.05)
        }
        _ = early.process(rms: 0.01, at: 1.0)
        #expect(abs(try #require(early.threshold) - 0.02) < 0.0001)
    }

    @Test func resetVoiceAllowsNewVoiceStarted() throws {
        var detector = VoiceActivityDetector(sensitivity: 0.5)
        var emitted: [(Double, ListenerEvent)] = []
        var threshold: Float?
        for step in 0...60 {
            let time = Double(step) * 0.05
            if step == 40 {
                threshold = detector.threshold
                detector.resetVoice()
            }
            let rms: Float = time < 1.0 - 0.0001 ? 0.01 : 0.2
            if let event = detector.process(rms: rms, at: time) { emitted.append((time, event)) }
        }
        #expect(emitted.count == 2)
        #expect(isClose(emitted[0].1, started: 1.0))
        #expect(isClose(emitted[1].1, started: 2.0))
        #expect(abs(try #require(emitted.last).0 - 2.1) < 0.001)
        #expect(detector.threshold == threshold)
    }
}
