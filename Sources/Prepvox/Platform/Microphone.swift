import AVFoundation
import Accelerate

struct MicrophoneUnavailableError: LocalizedError {
    var errorDescription: String? { "No microphone input is available" }
}

final class Microphone: @unchecked Sendable {
    typealias BufferHandler = @Sendable (AVAudioPCMBuffer) -> Void
    typealias LevelHandler = @Sendable (Float) -> Void

    var onConfigurationChange: (@Sendable () -> Void)?

    private let engine = AVAudioEngine()
    private let recordingLock = NSLock()
    private var recordingFile: AVAudioFile?
    private var handlers: (buffer: BufferHandler, level: LevelHandler)?
    private var configurationObserver: (any NSObjectProtocol)?
    private var isRunning = false

    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }

    func start(onBuffer: @escaping BufferHandler, onLevel: @escaping LevelHandler) throws {
        guard engine.inputNode.outputFormat(forBus: 0).channelCount > 0 else { throw MicrophoneUnavailableError() }
        handlers = (onBuffer, onLevel)
        installTap()
        isRunning = true
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.restartAfterConfigurationChange()
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
        configurationObserver = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        handlers = nil
        stopRecording()
    }

    func startRecording(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let format = engine.inputNode.outputFormat(forBus: 0)
        let file = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount,
            ],
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        recordingLock.withLock { recordingFile = file }
    }

    func stopRecording() {
        recordingLock.withLock { recordingFile = nil }
    }

    private func installTap() {
        guard let handlers else { return }
        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 4096, format: input.outputFormat(forBus: 0)) { [weak self] buffer, _ in
            handlers.level(Self.rms(of: buffer))
            handlers.buffer(buffer)
            self?.record(buffer)
        }
    }

    private func restartAfterConfigurationChange() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        installTap()
        try? engine.start()
        onConfigurationChange?()
    }

    private func record(_ buffer: AVAudioPCMBuffer) {
        recordingLock.withLock {
            guard let recordingFile,
                  recordingFile.processingFormat.sampleRate == buffer.format.sampleRate,
                  recordingFile.processingFormat.channelCount == buffer.format.channelCount else { return }
            try? recordingFile.write(from: buffer)
        }
    }

    private static func rms(of buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        return vDSP.rootMeanSquare(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)))
    }
}
