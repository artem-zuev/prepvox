import Foundation

public struct ElevenLabsVoice: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public enum ElevenLabsError: Error, Equatable {
    case http(status: Int, body: String)
    case socket(String)
}

public struct ElevenLabsClient: Sendable {
    public static let defaultVoiceId = "6WwXjDDEMyNmFG95zycZ"
    private static let api = URL(string: "https://api.elevenlabs.io/v1")!
    private static let chunkSize = 4800

    private let apiKey: String
    private let session: URLSession

    public init(apiKey: String, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session
    }

    private struct SpeechBody: Encodable {
        let text: String
        let modelId = "eleven_flash_v2_5"
        let previousText: String?

        enum CodingKeys: String, CodingKey {
            case text
            case modelId = "model_id"
            case previousText = "previous_text"
        }
    }

    private struct VoiceList: Decodable {
        struct Voice: Decodable {
            let voiceId: String
            let name: String

            enum CodingKeys: String, CodingKey {
                case voiceId = "voice_id"
                case name
            }
        }

        let voices: [Voice]
    }

    public func streamSpeech(text: String, voiceId: String, previousText: String?) -> AsyncThrowingStream<Data, Error> {
        var request = URLRequest(url: Self.api
            .appending(path: "text-to-speech")
            .appending(path: voiceId)
            .appending(path: "stream")
            .appending(queryItems: [URLQueryItem(name: "output_format", value: "pcm_24000")]))
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try? JSONEncoder().encode(SpeechBody(text: text, previousText: previousText))
        let speechRequest = request
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: speechRequest)
                    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                        var body = Data()
                        for try await byte in bytes { body.append(byte) }
                        throw ElevenLabsError.http(status: http.statusCode, body: String(decoding: body, as: UTF8.self))
                    }
                    var chunk = Data()
                    for try await byte in bytes {
                        chunk.append(byte)
                        if chunk.count == Self.chunkSize {
                            continuation.yield(chunk)
                            chunk = Data()
                        }
                    }
                    if chunk.count > 1 { continuation.yield(chunk.prefix(chunk.count & ~1)) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func voices() async throws -> [ElevenLabsVoice] {
        var request = URLRequest(url: Self.api.appending(path: "voices"))
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        let (data, response) = try await session.data(for: request)
        try Self.check(response, body: data)
        return try JSONDecoder().decode(VoiceList.self, from: data).voices.map { ElevenLabsVoice(id: $0.voiceId, name: $0.name) }
    }

    public func realtimeURLRequest(languageCode: String) -> URLRequest {
        var components = URLComponents(string: "wss://api.elevenlabs.io/v1/speech-to-text/realtime")!
        components.queryItems = [
            URLQueryItem(name: "model_id", value: "scribe_v2_realtime"),
            URLQueryItem(name: "audio_format", value: "pcm_16000"),
            URLQueryItem(name: "language_code", value: languageCode),
            URLQueryItem(name: "commit_strategy", value: "manual"),
            URLQueryItem(name: "include_timestamps", value: "true"),
        ]
        var request = URLRequest(url: components.url!)
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        return request
    }

    private static func check(_ response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return }
        throw ElevenLabsError.http(status: http.statusCode, body: String(decoding: body, as: UTF8.self))
    }
}
