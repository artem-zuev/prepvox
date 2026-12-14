import AVFoundation
import PrepvoxCore

@MainActor final class ElevenLabsRecognizer: LiveRecognizer {
    private(set) var failure: (any Error)?
    private let client: ElevenLabsClient
    private let languageCode: String
    private let feed = SocketFeed()
    private var socket: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var closing = false

    init(client: ElevenLabsClient, language: String) {
        self.client = client
        languageCode = Locale(identifier: language).language.languageCode?.identifier ?? language
    }

    func prepare() async throws {}

    func start() async throws -> AsyncStream<ListenerEvent> {
        await stop()
        let socket = URLSession.shared.webSocketTask(with: client.realtimeURLRequest(languageCode: languageCode))
        let (output, continuation) = AsyncStream<ListenerEvent>.makeStream()
        failure = nil
        closing = false
        self.socket = socket
        feed.open(socket)
        socket.resume()
        receiveTask = Task { [weak self] in
            do {
                receiving: while true {
                    switch RealtimeSTTEvent.decode(Self.data(of: try await socket.receive())) {
                    case .partial(let text) where !text.isEmpty:
                        continuation.yield(.partial(text))
                    case .committedWithTimestamps(let text, let words):
                        continuation.yield(.final(text, words: words))
                        if self?.closing ?? true { break receiving }
                    case .error(let message):
                        throw ElevenLabsError.socket(message)
                    default:
                        break
                    }
                }
            } catch {
                if self?.closing == false { self?.failure = error }
            }
            continuation.finish()
        }
        return output
    }

    nonisolated func append(_ buffer: AVAudioPCMBuffer) {
        feed.append(buffer)
    }

    func commitSegment() {
        feed.commit()
    }

    func setListening(_ listening: Bool) {
        feed.setListening(listening)
    }

    func stop() async {
        guard let socket, let receiveTask else { return }
        self.socket = nil
        self.receiveTask = nil
        closing = true
        let awaitingTranscript = feed.commit()
        feed.close()
        let closer = Task {
            if awaitingTranscript { try? await Task.sleep(for: .seconds(2)) }
            socket.cancel(with: .normalClosure, reason: nil)
        }
        await receiveTask.value
        closer.cancel()
        socket.cancel(with: .normalClosure, reason: nil)
    }

    private static func data(of message: URLSessionWebSocketTask.Message) -> Data {
        switch message {
        case .string(let text): Data(text.utf8)
        case .data(let data): data
        @unknown default: Data()
        }
    }
}

private final class SocketFeed: @unchecked Sendable {
    private static let chunkFrames = 1600
    private let lock = NSLock()
    private let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private var socket: URLSessionWebSocketTask?
    private var converter: AVAudioConverter?
    private var pending = Data()
    private var uncommitted = false
    private var listening = false

    func open(_ socket: URLSessionWebSocketTask) {
        lock.withLock {
            self.socket = socket
            converter = nil
            pending = Data()
            uncommitted = false
        }
    }

    func close() {
        lock.withLock {
            socket = nil
            converter = nil
            pending = Data()
            listening = false
        }
    }

    func setListening(_ listening: Bool) {
        lock.withLock { self.listening = listening }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard listening, socket != nil, let converted = convert(buffer), let samples = converted.int16ChannelData?[0] else { return }
            pending.append(Data(bytes: samples, count: Int(converted.frameLength) * 2))
            if pending.count >= Self.chunkFrames * 2 { sendPending() }
        }
    }

    @discardableResult
    func commit() -> Bool {
        lock.withLock {
            if !pending.isEmpty { sendPending() }
            guard uncommitted else { return false }
            send(InputAudioChunk(audio: Data(), commit: true))
            uncommitted = false
            return true
        }
    }

    private func sendPending() {
        send(InputAudioChunk(audio: pending))
        pending = Data()
        uncommitted = true
    }

    private func send(_ chunk: InputAudioChunk) {
        guard let socket, let data = try? JSONEncoder().encode(chunk) else { return }
        socket.send(.string(String(decoding: data, as: UTF8.self))) { _ in }
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
        }
        return converter?.convert(buffer)
    }
}
