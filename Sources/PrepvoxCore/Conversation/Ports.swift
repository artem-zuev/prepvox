import Foundation

public enum ListenerEvent: Equatable, Sendable {
    case voiceStarted(at: TimeInterval)
    case voiceStopped(at: TimeInterval)
    case partial(String)
    case final(String, words: [TimedWord])
}

public protocol InterviewerLLM: Sendable {
    func reply(to history: [Message]) -> AsyncThrowingStream<String, Error>
}

@MainActor public protocol SpeechOutput: AnyObject {
    var onPhraseStarted: ((Int) -> Void)? { get set }
    func enqueue(_ phrase: String)
    func finish() async
    func stop()
}

@MainActor public protocol RecognizerControl: AnyObject {
    func commitSegment()
    func setListening(_ listening: Bool)
}
