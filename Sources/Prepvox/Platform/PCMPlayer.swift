import AVFoundation
import os

final class PCMPlayer: @unchecked Sendable {
    private static let logger = Logger(subsystem: "io.github.artem-zuev.prepvox", category: "audio")

    private let lock = NSLock()
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false)!
    private var converters: [AVAudioFormat: AVAudioConverter] = [:]
    private var deviceUID: String?
    private var configurationObserver: (any NSObjectProtocol)?

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.handleConfigurationChange()
        }
    }

    deinit {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
    }

    func setOutputDevice(uid: String?) {
        lock.withLock {
            deviceUID = uid
            node.stop()
            engine.stop()
            applyOutputDevice()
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

    private func handleConfigurationChange() {
        lock.withLock {
            node.stop()
            applyOutputDevice()
        }
    }

    private func applyOutputDevice() {
        let unit = engine.outputNode.auAudioUnit
        guard let deviceID = deviceUID.flatMap(AudioDevices.deviceID(uid:)) ?? AudioDevices.defaultOutputID(),
              unit.deviceID != deviceID else { return }
        do {
            try unit.setDeviceID(deviceID)
        } catch {
            Self.logger.error("Output device not applied: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func startEngineIfNeeded() -> Bool {
        guard !engine.isRunning else { return true }
        do {
            try engine.start()
            return true
        } catch {
            Self.logger.error("Player engine failed to start: \(error.localizedDescription, privacy: .public)")
            return false
        }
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
