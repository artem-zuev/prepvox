import AVFoundation
import PrepvoxCore

@MainActor final class ElevenLabsRecognizer: LiveRecognizer {
    private(set) var failure: (any Error)?
    private let client: ElevenLabsClient
    private let languageCode: String
    private let feed = SocketFeed()
    private var socket: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var continuation: AsyncStream<ListenerEvent>.Continuation?
    private var closing = false
    private var drops: [TimeInterval] = []

    init(client: ElevenLabsClient, language: String) {
        self.client = client
        languageCode = Locale(identifier: language).language.languageCode?.identifier ?? language
    }

    func prepare() async throws {}

    func start() async throws -> AsyncStream<ListenerEvent> {
        await stop()
        let (output, continuation) = AsyncStream<ListenerEvent>.makeStream()
        failure = nil
        closing = false
        drops = []
        self.continuation = continuation
        connect(continuation)
        return output
    }

    nonisolated func append(_ buffer: AVAudioPCMBuffer) {
        guard feed.append(buffer) else { return }
        Task { @MainActor [weak self] in self?.reconnect() }
    }

    func commitSegment() {
        feed.commit()
    }

    func setListening(_ listening: Bool) {
        feed.setListening(listening)
        if listening { reconnect() }
    }

    func stop() async {
        guard let socket, let receiveTask else { return }
        let continuation = self.continuation
        self.socket = nil
        self.receiveTask = nil
        self.continuation = nil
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
        continuation?.finish()
    }

    private func reconnect() {
        guard let continuation, feed.isDisconnected else { return }
        connect(continuation)
    }

    private func connect(_ continuation: AsyncStream<ListenerEvent>.Continuation) {
        let socket = URLSession.uncached.webSocketTask(with: client.realtimeURLRequest(languageCode: languageCode))
        self.socket = socket
        socket.resume()
        feed.open(socket)
        receiveTask = receive(from: socket, into: continuation)
    }

    private func receive(from socket: URLSessionWebSocketTask, into continuation: AsyncStream<ListenerEvent>.Continuation) -> Task<Void, Never> {
        Task { [weak self] in
            var connected = false
            var lastPartial = ""
            do {
                receiving: while true {
                    let event = RealtimeSTTEvent.decode(Self.data(of: try await socket.receive()))
                    connected = true
                    switch event {
                    case .partial(let text) where !text.isEmpty:
                        lastPartial = text
                        continuation.yield(.partial(text))
                    case .committedWithTimestamps(let text, let words):
                        lastPartial = ""
                        continuation.yield(.final(text, words: words))
                        if self?.closing ?? true { break receiving }
                    case .error(let message):
                        throw ElevenLabsError.socket(message)
                    default:
                        break
                    }
                }
            } catch {
                socket.cancel(with: .goingAway, reason: nil)
                if let self, !closing {
                    if !lastPartial.isEmpty { continuation.yield(.final(lastPartial, words: [])) }
                    if connected, !(error is ElevenLabsError), registerDrop() {
                        feed.disconnect()
                        return
                    }
                    failure = error
                }
            }
            continuation.finish()
        }
    }

    private func registerDrop() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        drops = drops.filter { now - $0 < 60 } + [now]
        return drops.count <= 3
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
    private static let chunkBytes = 1600 * 2
    private static let backlogBytes = 16_000 * 2
    private let lock = NSLock()
    private let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private var socket: URLSessionWebSocketTask?
    private var converter: AVAudioConverter?
    private var pending = Data()
    private var uncommitted = false
    private var listening = false
    private var disconnected = false
    private var reconnectRequested = false
    private var commitOnReconnect = false

    var isDisconnected: Bool {
        lock.withLock { disconnected }
    }

    func open(_ socket: URLSessionWebSocketTask) {
        lock.withLock {
            self.socket = socket
            uncommitted = false
            disconnected = false
            reconnectRequested = false
            while pending.count >= Self.chunkBytes {
                sendAudio(Data(pending.prefix(Self.chunkBytes)))
                pending = Data(pending.dropFirst(Self.chunkBytes))
            }
            if commitOnReconnect { commitPending() }
            commitOnReconnect = false
        }
    }

    func disconnect() {
        lock.withLock {
            socket = nil
            disconnected = true
            reconnectRequested = false
        }
    }

    func close() {
        lock.withLock {
            socket = nil
            converter = nil
            pending = Data()
            listening = false
            disconnected = false
            reconnectRequested = false
            commitOnReconnect = false
        }
    }

    func setListening(_ listening: Bool) {
        lock.withLock { self.listening = listening }
    }

    func append(_ buffer: AVAudioPCMBuffer) -> Bool {
        lock.withLock {
            guard listening, socket != nil || disconnected,
                  let converted = convert(buffer), let samples = converted.int16ChannelData?[0] else { return false }
            pending.append(Data(bytes: samples, count: Int(converted.frameLength) * 2))
            guard !disconnected else {
                if pending.count > Self.backlogBytes { pending = Data(pending.suffix(Self.backlogBytes)) }
                defer { reconnectRequested = true }
                return !reconnectRequested
            }
            if pending.count >= Self.chunkBytes {
                sendAudio(pending)
                pending = Data()
            }
            return false
        }
    }

    @discardableResult
    func commit() -> Bool {
        lock.withLock {
            guard !disconnected else {
                commitOnReconnect = true
                return false
            }
            return commitPending()
        }
    }

    @discardableResult
    private func commitPending() -> Bool {
        if !pending.isEmpty {
            sendAudio(pending)
            pending = Data()
        }
        guard uncommitted else { return false }
        send(InputAudioChunk(audio: Data(), commit: true))
        uncommitted = false
        return true
    }

    private func sendAudio(_ audio: Data) {
        send(InputAudioChunk(audio: audio))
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
