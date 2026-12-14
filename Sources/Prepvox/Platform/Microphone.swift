import AVFoundation
import Accelerate

struct MicrophoneUnavailableError: LocalizedError {
    var errorDescription: String? { String(localized: "No microphone input is available") }
}

struct RecordingFormatChangedError: LocalizedError {
    var errorDescription: String? { String(localized: "Recording stopped: the microphone format changed") }
}

final class Microphone: @unchecked Sendable {
    typealias BufferHandler = @Sendable (AVAudioPCMBuffer) -> Void
    typealias LevelHandler = @Sendable (Float) -> Void

    var onConfigurationChange: (@Sendable ((any Error)?) -> Void)?

    private var engine = AVAudioEngine()
    private var deviceUID: String?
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

    func start(deviceUID: String?, onBuffer: @escaping BufferHandler, onLevel: @escaping LevelHandler) throws {
        stop()
        engine = AVAudioEngine()
        self.deviceUID = deviceUID
        applyInputDevice()
        guard let format = usableInputFormat else { throw MicrophoneUnavailableError() }
        handlers = (onBuffer, onLevel)
        installTap(format: format)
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
                AVFormatIDKey: format.sampleRate > 48_000 ? kAudioFormatAppleLossless : kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount,
            ],
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        recordingLock.withLock {
            recordingFile?.close()
            recordingFile = file
        }
    }

    func stopRecording() {
        recordingLock.withLock {
            recordingFile?.close()
            recordingFile = nil
        }
    }

    private var usableInputFormat: AVAudioFormat? {
        let format = engine.inputNode.outputFormat(forBus: 0)
        return format.channelCount > 0 && format.sampleRate > 0 ? format : nil
    }

    private func applyInputDevice() {
        let unit = engine.inputNode.auAudioUnit
        guard let deviceUID, let deviceID = AudioDevices.deviceID(uid: deviceUID) ?? AudioDevices.defaultInputID(),
              unit.deviceID != deviceID else { return }
        try? unit.setDeviceID(deviceID)
    }

    private func installTap(format: AVAudioFormat) {
        guard let handlers else { return }
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            handlers.level(Self.rms(of: buffer))
            handlers.buffer(buffer)
            self?.record(buffer)
        }
    }

    private func restartAfterConfigurationChange() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        applyInputDevice()
        guard let format = usableInputFormat else {
            onConfigurationChange?(MicrophoneUnavailableError())
            return
        }
        installTap(format: format)
        do {
            try engine.start()
            onConfigurationChange?(recordingAccepts(format) ? nil : RecordingFormatChangedError())
        } catch {
            onConfigurationChange?(error)
        }
    }

    private func recordingAccepts(_ format: AVAudioFormat) -> Bool {
        recordingLock.withLock {
            recordingFile.map { $0.processingFormat.sampleRate == format.sampleRate && $0.processingFormat.channelCount == format.channelCount } ?? true
        }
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
