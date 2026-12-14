import Foundation
import Testing
@testable import PrepvoxCore

private func reply(_ status: Int, _ body: Data) -> @Sendable (URLRequest) throws -> (HTTPURLResponse, Data) {
    { request in
        (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, body)
    }
}

private func collect(_ stream: AsyncThrowingStream<Data, Error>) async -> ([Data], Error?) {
    var chunks: [Data] = []
    do {
        for try await chunk in stream { chunks.append(chunk) }
        return (chunks, nil)
    } catch {
        return (chunks, error)
    }
}

extension NetworkTests {
    @Suite struct ElevenLabsClientTests {
        @Test func streamSpeechRequestShape() async throws {
            let client = ElevenLabsClient(apiKey: "xi-test", session: StubURLProtocol.session(handler: reply(200, Data())))
            _ = await collect(client.streamSpeech(text: "How are you?", voiceId: "voice123", previousText: "Hello."))
            let request = try #require(StubURLProtocol.requests.first)
            #expect(request.httpMethod == "POST")
            #expect(request.timeoutInterval == 10)
            #expect(request.url?.absoluteString == "https://api.elevenlabs.io/v1/text-to-speech/voice123/stream?output_format=pcm_24000")
            #expect(request.value(forHTTPHeaderField: "xi-api-key") == "xi-test")
            #expect(request.value(forHTTPHeaderField: "content-type") == "application/json")
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["text"] as? String == "How are you?")
            #expect(json["model_id"] as? String == "eleven_flash_v2_5")
            #expect(json["previous_text"] as? String == "Hello.")
        }

        @Test func streamSpeechOmitsMissingPreviousText() async throws {
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session(handler: reply(200, Data())))
            _ = await collect(client.streamSpeech(text: "Hi", voiceId: "v", previousText: nil))
            let request = try #require(StubURLProtocol.requests.first)
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["previous_text"] == nil)
        }

        @Test func streamSpeechChunksKeepSampleAlignment() async {
            let body = Data((0..<9603).map { UInt8($0 % 251) })
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session(handler: reply(200, body)))
            let (chunks, error) = await collect(client.streamSpeech(text: "Hi", voiceId: "v", previousText: nil))
            #expect(error == nil)
            #expect(chunks.map(\.count) == [4800, 4800, 2])
            #expect(chunks.reduce(Data(), +) == body.prefix(9602))
        }

        @Test func streamSpeechDropsTrailingHalfSample() async {
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session(handler: reply(200, Data([1, 2, 3]))))
            let (chunks, _) = await collect(client.streamSpeech(text: "Hi", voiceId: "v", previousText: nil))
            #expect(chunks == [Data([1, 2])])
        }

        @Test func streamSpeechThrowsHTTPError() async {
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session(handler: reply(401, Data("bad key".utf8))))
            let (chunks, error) = await collect(client.streamSpeech(text: "Hi", voiceId: "v", previousText: nil))
            #expect(chunks.isEmpty)
            #expect(error as? ElevenLabsError == .http(status: 401, body: "bad key"))
        }

        @Test func voicesDecodes() async throws {
            let body = #"{"voices":[{"voice_id":"JBFqnCBsd6RMkjVDRZzb","name":"George","labels":{"accent":"british"}},{"voice_id":"x1","name":"Aria","labels":{}}]}"#
            let client = ElevenLabsClient(apiKey: "xi-test", session: StubURLProtocol.session(handler: reply(200, Data(body.utf8))))
            let voices = try await client.voices()
            #expect(voices == [ElevenLabsVoice(id: "JBFqnCBsd6RMkjVDRZzb", name: "George"), ElevenLabsVoice(id: "x1", name: "Aria")])
            let request = try #require(StubURLProtocol.requests.first)
            #expect(request.httpMethod == "GET")
            #expect(request.url?.absoluteString == "https://api.elevenlabs.io/v1/voices")
            #expect(request.value(forHTTPHeaderField: "xi-api-key") == "xi-test")
        }

        @Test func voicesThrowsHTTPError() async {
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session(handler: reply(401, Data("missing_permissions".utf8))))
            await #expect(throws: ElevenLabsError.http(status: 401, body: "missing_permissions")) { try await client.voices() }
        }

        @Test func realtimeRequest() throws {
            let request = ElevenLabsClient(apiKey: "xi-test").realtimeURLRequest(languageCode: "en")
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(components.scheme == "wss")
            #expect(components.host == "api.elevenlabs.io")
            #expect(components.path == "/v1/speech-to-text/realtime")
            let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })
            #expect(query == [
                "model_id": "scribe_v2_realtime",
                "audio_format": "pcm_16000",
                "language_code": "en",
                "commit_strategy": "manual",
                "include_timestamps": "true",
            ])
            #expect(request.value(forHTTPHeaderField: "xi-api-key") == "xi-test")
        }
    }
}
