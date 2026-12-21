import AVFoundation
import Accelerate

struct MicrophoneUnavailableError: LocalizedError {
    var errorDescription: String? { String(localized: "No microphone input is available") }
}

final class Microphone: @unchecked Sendable {
    typealias BufferHandler = @Sendable (AVAudioPCMBuffer) -> Void
    typealias LevelHandler = @Sendable (Float) -> Void

    var onConfigurationChange: (@Sendable ((any Error)?) -> Void)?

    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false)!
    private let queue = DispatchQueue(label: "io.github.artem-zuev.prepvox.microphone")
    private let recordingLock = NSLock()
    private var recordingFile: AVAudioFile?
    private var session: AVCaptureSession?
    private var receiver: Receiver?
    private var observers: [any NSObjectProtocol] = []

    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }

    func start(deviceUID: String?, onBuffer: @escaping BufferHandler, onLevel: @escaping LevelHandler) throws {
        stop()
        guard let device = deviceUID.flatMap(AVCaptureDevice.init(uniqueID:)) ?? AVCaptureDevice.default(for: .audio) else {
            throw MicrophoneUnavailableError()
        }
        let session = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: true,
        ]
        guard session.canAddInput(input), session.canAddOutput(output) else { throw MicrophoneUnavailableError() }
        session.addInput(input)
        session.addOutput(output)
        let receiver = Receiver { [weak self] buffer in
            onLevel(Self.rms(of: buffer))
            onBuffer(buffer)
            self?.record(buffer)
        }
        output.setSampleBufferDelegate(receiver, queue: queue)
        observers = [
            NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: device, queue: .main) { [weak self] _ in
                self?.switchToDefaultDevice()
            },
            NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] notification in
                self?.onConfigurationChange?(notification.userInfo?[AVCaptureSessionErrorKey] as? Error ?? MicrophoneUnavailableError())
            },
        ]
        session.startRunning()
        self.session = session
        self.receiver = receiver
    }

    func stop() {
        guard let session else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        session.stopRunning()
        self.session = nil
        receiver = nil
        stopRecording()
    }

    func startRecording(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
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

    private func switchToDefaultDevice() {
        guard let session else { return }
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        let input = AVCaptureDevice.default(for: .audio).flatMap { try? AVCaptureDeviceInput(device: $0) }
        if let input, session.canAddInput(input) { session.addInput(input) }
        session.commitConfiguration()
        onConfigurationChange?(session.inputs.isEmpty ? MicrophoneUnavailableError() : nil)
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

private final class Receiver: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    private let deliver: @Sendable (AVAudioPCMBuffer) -> Void

    init(deliver: @escaping @Sendable (AVAudioPCMBuffer) -> Void) {
        self.deliver = deliver
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let description = sampleBuffer.formatDescription else { return }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let frames = AVAudioFrameCount(sampleBuffer.numSamples)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
        buffer.frameLength = frames
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList
        ) == noErr else { return }
        deliver(buffer)
    }
}

struct MicrophoneDeniedError: LocalizedError {
    var errorDescription: String? { String(localized: "Microphone access is denied") }
}
