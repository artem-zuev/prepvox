import AVFoundation

final class PCMPlayer: @unchecked Sendable {
    private let lock = NSLock()
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false)!
    private var converters: [AVAudioFormat: AVAudioConverter] = [:]

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
    }

    func setOutputDevice(uid: String?) {
        lock.withLock {
            node.stop()
            engine.stop()
            guard let unit = engine.outputNode.audioUnit,
                  var deviceID = uid.flatMap(AudioDevices.deviceID(uid:)) ?? AudioDevices.defaultOutputID() else { return }
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &deviceID, UInt32(MemoryLayout<AudioDeviceID>.size))
        }
    }

    func play(_ buffer: AVAudioPCMBuffer, completion: @escaping @Sendable () -> Void) {
        let scheduled = lock.withLock {
            guard let converted = convert(buffer), startEngineIfNeeded() else { return false }
            node.scheduleBuffer(converted, completionCallbackType: .dataPlayedBack) { _ in completion() }
            if !node.isPlaying { node.play() }
            return true
        }
        if !scheduled { completion() }
    }

    func stop() {
        lock.withLock {
            node.stop()
            node.reset()
            converters.values.forEach { $0.reset() }
        }
    }

    private func startEngineIfNeeded() -> Bool {
        guard !engine.isRunning else { return true }
        return (try? engine.start()) != nil
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.format != format else { return buffer }
        guard let converter = converter(from: buffer.format) else { return nil }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 4096
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var input: AVAudioPCMBuffer? = buffer
        let status = converter.convert(to: output, error: nil) { _, inputStatus in
            guard let pending = input else {
                inputStatus.pointee = .noDataNow
                return nil
            }
            input = nil
            inputStatus.pointee = .haveData
            return pending
        }
        return status != .error && output.frameLength > 0 ? output : nil
    }

    private func converter(from source: AVAudioFormat) -> AVAudioConverter? {
        if let cached = converters[source] { return cached }
        let converter = AVAudioConverter(from: source, to: format)
        converters[source] = converter
        return converter
    }
}
