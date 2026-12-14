import Foundation

public struct InputAudioChunk: Encodable, Sendable {
    public var audio: Data
    public var commit: Bool

    public init(audio: Data, commit: Bool = false) {
        self.audio = audio
        self.commit = commit
    }

    private enum CodingKeys: String, CodingKey {
        case messageType = "message_type"
        case audio = "audio_base_64"
        case commit
        case sampleRate = "sample_rate"
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode("input_audio_chunk", forKey: .messageType)
        try container.encode(audio.base64EncodedString(), forKey: .audio)
        try container.encode(commit, forKey: .commit)
        try container.encode(16_000, forKey: .sampleRate)
    }
}

public enum RealtimeSTTEvent: Equatable, Sendable {
    case sessionStarted
    case partial(String)
    case committed(String)
    case committedWithTimestamps(String, words: [TimedWord])
    case error(String)
    case other

    private static let errorTypes: Set = [
        "error", "auth_error", "quota_exceeded", "transcriber_error", "input_error", "invalid_request",
        "unaccepted_terms", "rate_limited", "queue_overflow", "resource_exhausted", "chunk_size_exceeded",
    ]

    private struct Message: Decodable {
        struct Word: Decodable {
            var text: String
            var type: String
            var logprob: Double?
            var start: Double?
            var end: Double?
        }

        var messageType: String
        var text: String?
        var words: [Word]?
        var message: String?
        var error: String?

        enum CodingKeys: String, CodingKey {
            case messageType = "message_type"
            case text, words, message, error
        }
    }

    public static func decode(_ data: Data) -> RealtimeSTTEvent {
        guard let message = try? JSONDecoder().decode(Message.self, from: data) else { return .other }
        let text = message.text ?? ""
        switch message.messageType {
        case "session_started":
            return .sessionStarted
        case "partial_transcript":
            return .partial(text)
        case "committed_transcript":
            return .committed(text)
        case "committed_transcript_with_timestamps":
            let words = (message.words ?? []).compactMap { word -> TimedWord? in
                guard word.type == "word", let start = word.start, let end = word.end else { return nil }
                return TimedWord(text: word.text, start: start, end: end, confidence: word.logprob.map { exp($0) })
            }
            return .committedWithTimestamps(text, words: words)
        case let type where errorTypes.contains(type):
            return .error(message.message ?? message.error ?? type)
        default:
            return .other
        }
    }
}
