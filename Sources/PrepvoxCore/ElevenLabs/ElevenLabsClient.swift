import Foundation

public struct VoicePersona: Codable, Hashable, Sendable {
    public enum Gender: String, Codable, Sendable { case female, male }
    public enum Age: String, Codable, Sendable { case young, middleAged = "middle-aged", old }

    public let gender: Gender
    public let age: Age

    public init(gender: Gender, age: Age) {
        self.gender = gender
        self.age = age
    }

    init?(genderLabel: String?, ageLabel: String?) {
        guard let gender = genderLabel.flatMap({ Gender(rawValue: $0.lowercased()) }) else { return nil }
        let age = ageLabel.map { $0.lowercased().replacingOccurrences(of: "_", with: "-").replacingOccurrences(of: " ", with: "-") }
        self.init(gender: gender, age: age.flatMap(Age.init(rawValue:)) ?? .middleAged)
    }
}

public struct ElevenLabsVoice: Identifiable, Hashable, Sendable {
    public struct Preview: Hashable, Sendable {
        public let url: URL
        public let language: String?
    }

    public let id: String
    public let name: String
    public let traits: String
    public let persona: VoicePersona?
    public let previews: [Preview]

    public func preview(for language: String) -> Preview? {
        let wanted = Self.tag(language)
        return previews.first { $0.language.map(Self.tag) == wanted }
            ?? previews.first { $0.language.map(Self.baseTag) == Self.baseTag(wanted) }
            ?? previews.first { $0.language == nil }
    }

    private static func tag(_ code: String) -> String {
        code.replacingOccurrences(of: "_", with: "-").lowercased()
    }

    private static func baseTag(_ code: String) -> String {
        String(tag(code).prefix { $0 != "-" })
    }
}

public enum ElevenLabsError: Error, Equatable {
    case http(status: Int, body: String)
    case socket(String)

    public var detail: String? {
        guard case .http(_, let body) = self,
              let json = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any] else { return nil }
        return (json["detail"] as? [String: Any])?["message"] as? String ?? json["detail"] as? String
    }
}

public struct ElevenLabsClient: Sendable {
    public static let defaultVoiceId = "6WwXjDDEMyNmFG95zycZ"
    private static let api = URL(string: "https://api.elevenlabs.io/v1")!
    private static let apiV2 = URL(string: "https://api.elevenlabs.io/v2")!
    private static let chunkSize = 4800

    private let apiKey: String
    private let session: URLSession

    public init(apiKey: String, session: URLSession = .uncached) {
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

    private struct VoicePage: Decodable {
        struct Voice: Decodable {
            struct VerifiedLanguage: Decodable {
                let language: String?
                let locale: String?
                let previewURL: String?

                enum CodingKeys: String, CodingKey {
                    case language, locale
                    case previewURL = "preview_url"
                }
            }

            let voiceId: String?
            let name: String?
            let labels: [String: String?]?
            let previewURL: String?
            let verifiedLanguages: [VerifiedLanguage]?

            enum CodingKeys: String, CodingKey {
                case voiceId = "voice_id"
                case name, labels
                case previewURL = "preview_url"
                case verifiedLanguages = "verified_languages"
            }

            var voice: ElevenLabsVoice? {
                guard let voiceId else { return nil }
                let traits = ["gender", "accent", "age"]
                    .compactMap { labels?[$0] ?? nil }
                    .filter { !$0.isEmpty }
                    .map { $0.replacingOccurrences(of: "_", with: " ") }
                    .joined(separator: " · ")
                let localized = (verifiedLanguages ?? []).compactMap { item -> ElevenLabsVoice.Preview? in
                    guard let language = item.locale ?? item.language,
                          let url = item.previewURL.flatMap(URL.init(string:)) else { return nil }
                    return ElevenLabsVoice.Preview(url: url, language: language)
                }
                let general = previewURL.flatMap(URL.init(string:)).map { ElevenLabsVoice.Preview(url: $0, language: nil) }
                let persona = VoicePersona(genderLabel: labels?["gender"] ?? nil, ageLabel: labels?["age"] ?? nil)
                return ElevenLabsVoice(id: voiceId, name: name ?? voiceId, traits: traits, persona: persona, previews: localized + [general].compactMap { $0 })
            }
        }

        let voices: [Voice]
        let hasMore: Bool
        let nextPageToken: String?

        enum CodingKeys: String, CodingKey {
            case voices
            case hasMore = "has_more"
            case nextPageToken = "next_page_token"
        }
    }

    private struct SharedVoicePage: Decodable {
        struct Voice: Decodable {
            let publicOwnerId: String
            let voiceId: String
            let name: String?

            enum CodingKeys: String, CodingKey {
                case publicOwnerId = "public_owner_id"
                case voiceId = "voice_id"
                case name
            }
        }

        let voices: [Voice]
    }

    private struct AddedVoice: Decodable {
        let voiceId: String

        enum CodingKeys: String, CodingKey {
            case voiceId = "voice_id"
        }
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
        var voices: [ElevenLabsVoice] = []
        var pageToken: String?
        repeat {
            var query = [URLQueryItem(name: "page_size", value: "100"), URLQueryItem(name: "include_total_count", value: "false")]
            if let pageToken { query.append(URLQueryItem(name: "next_page_token", value: pageToken)) }
            let data = try await send(URLRequest(url: Self.apiV2.appending(path: "voices").appending(queryItems: query)))
            let page = try JSONDecoder().decode(VoicePage.self, from: data)
            voices += page.voices.compactMap(\.voice)
            pageToken = page.hasMore ? page.nextPageToken : nil
        } while pageToken != nil
        return voices
    }

    public func addLibraryVoice(id: String) async throws -> String? {
        let search = Self.api.appending(path: "shared-voices").appending(queryItems: [
            URLQueryItem(name: "search", value: id),
            URLQueryItem(name: "page_size", value: "100"),
        ])
        let found = try JSONDecoder().decode(SharedVoicePage.self, from: try await send(URLRequest(url: search)))
        guard let voice = found.voices.first(where: { $0.voiceId == id }) else { return nil }
        var add = URLRequest(url: Self.api.appending(path: "voices").appending(path: "add").appending(path: voice.publicOwnerId).appending(path: id))
        add.httpMethod = "POST"
        add.setValue("application/json", forHTTPHeaderField: "content-type")
        add.httpBody = try JSONEncoder().encode(["new_name": voice.name ?? id])
        return try JSONDecoder().decode(AddedVoice.self, from: try await send(add)).voiceId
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

    private func send(_ request: URLRequest) async throws -> Data {
        var request = request
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        let (data, response) = try await session.data(for: request)
        try Self.check(response, body: data)
        return data
    }

    private static func check(_ response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) else { return }
        throw ElevenLabsError.http(status: http.statusCode, body: String(decoding: body, as: UTF8.self))
    }
}
