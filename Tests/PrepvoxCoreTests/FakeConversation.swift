import Foundation
import Synchronization
@testable import PrepvoxCore

struct Failure: LocalizedError {
    var errorDescription: String? { "Network is down" }
}

final class FakeLLM: InterviewerLLM {
    final class Call: Sendable {
        let messages: [Message]
        private let continuation: AsyncThrowingStream<String, Error>.Continuation
        private let cancelled = Mutex(false)

        init(messages: [Message], continuation: AsyncThrowingStream<String, Error>.Continuation) {
            self.messages = messages
            self.continuation = continuation
        }

        var isCancelled: Bool { cancelled.withLock { $0 } }
        func yield(_ text: String) { continuation.yield(text) }
        func finish() { continuation.finish() }
        func fail(_ error: Error) { continuation.finish(throwing: error) }
        func markCancelled() { cancelled.withLock { $0 = true } }
    }

    private let recorded = Mutex<[Call]>([])
    var calls: [Call] { recorded.withLock { $0 } }

    func reply(to history: [Message]) -> AsyncThrowingStream<String, Error> {
        let (stream, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        let call = Call(messages: history, continuation: continuation)
        continuation.onTermination = { if case .cancelled = $0 { call.markCancelled() } }
        recorded.withLock { $0.append(call) }
        return stream
    }
}

@MainActor final class FakeRecognizer: RecognizerControl {
    private(set) var commits = 0
    private(set) var listening: [Bool] = []
    func commitSegment() { commits += 1 }
    func setListening(_ listening: Bool) { self.listening.append(listening) }
}
