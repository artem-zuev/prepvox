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
            let body = #"""
            {"voices":[{"voice_id":"v1","name":"Eldrin","category":"premade","description":"Warm",
              "labels":{"gender":"male","accent":"british","age":"middle_aged","use_case":"narration"},
              "preview_url":"https://cdn.example/general.mp3",
              "verified_languages":[{"language":"en","model_id":"eleven_multilingual_v2","accent":"british","locale":"en-GB","preview_url":"https://cdn.example/en-gb.mp3"},
                                    {"language":"de","model_id":"eleven_multilingual_v2","preview_url":"https://cdn.example/de.mp3"}]}],
             "has_more":false,"total_count":1,"next_page_token":null}
            """#
            let client = ElevenLabsClient(apiKey: "xi-test", session: StubURLProtocol.session(handler: reply(200, Data(body.utf8))))
            let voices = try await client.voices()
            #expect(voices == [ElevenLabsVoice(id: "v1", name: "Eldrin", traits: "male · british · middle aged", persona: VoicePersona(gender: .male, age: .middleAged), previews: [
                .init(url: URL(string: "https://cdn.example/en-gb.mp3")!, language: "en-GB"),
                .init(url: URL(string: "https://cdn.example/de.mp3")!, language: "de"),
                .init(url: URL(string: "https://cdn.example/general.mp3")!, language: nil),
            ])])
            let request = try #require(StubURLProtocol.requests.first)
            #expect(StubURLProtocol.requests.count == 1)
            #expect(request.httpMethod == "GET")
            #expect(request.url?.absoluteString == "https://api.elevenlabs.io/v2/voices?page_size=100&include_total_count=false")
            #expect(request.value(forHTTPHeaderField: "xi-api-key") == "xi-test")
        }

        @Test func voicesTolerateMissingAndNullFields() async throws {
            let body = #"""
            {"voices":[{"voice_id":"a","name":null,"labels":null,"preview_url":null,"verified_languages":null},
                       {"voice_id":"b","name":"Bea","labels":{"gender":null,"accent":"","age":"young"},"preview_url":"",
                        "verified_languages":[{"language":"en","model_id":"m","locale":null,"preview_url":null}]},
                       {"voice_id":"c"},
                       {"name":"No id"}],
             "has_more":false}
            """#
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session(handler: reply(200, Data(body.utf8))))
            let voices = try await client.voices()
            #expect(voices == [
                ElevenLabsVoice(id: "a", name: "a", traits: "", persona: nil, previews: []),
                ElevenLabsVoice(id: "b", name: "Bea", traits: "young", persona: nil, previews: []),
                ElevenLabsVoice(id: "c", name: "c", traits: "", persona: nil, previews: []),
            ])
        }

        @Test func voicesFollowPages() async throws {
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session { request in
                let token = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "next_page_token" }?.value
                let body = token == "p2"
                    ? #"{"voices":[{"voice_id":"second","name":"Two"}],"has_more":false,"next_page_token":null}"#
                    : #"{"voices":[{"voice_id":"first","name":"One"}],"has_more":true,"next_page_token":"p2"}"#
                return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            })
            let voices = try await client.voices()
            #expect(voices.map(\.id) == ["first", "second"])
            #expect(StubURLProtocol.requests.map { $0.url?.absoluteString } == [
                "https://api.elevenlabs.io/v2/voices?page_size=100&include_total_count=false",
                "https://api.elevenlabs.io/v2/voices?page_size=100&include_total_count=false&next_page_token=p2",
            ])
        }

        @Test func voicesThrowsHTTPError() async {
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session(handler: reply(401, Data("missing_permissions".utf8))))
            await #expect(throws: ElevenLabsError.http(status: 401, body: "missing_permissions")) { try await client.voices() }
        }

        @Test func previewPrefersLocaleThenLanguageThenGeneral() {
            let general = ElevenLabsVoice.Preview(url: URL(string: "https://cdn.example/general.mp3")!, language: nil)
            let enGB = ElevenLabsVoice.Preview(url: URL(string: "https://cdn.example/en-gb.mp3")!, language: "en-GB")
            let enUS = ElevenLabsVoice.Preview(url: URL(string: "https://cdn.example/en-us.mp3")!, language: "en_us")
            let de = ElevenLabsVoice.Preview(url: URL(string: "https://cdn.example/de.mp3")!, language: "de")
            let voice = ElevenLabsVoice(id: "v", name: "V", traits: "", persona: nil, previews: [enGB, enUS, de, general])
            #expect(voice.preview(for: "en-US") == enUS)
            #expect(voice.preview(for: "en-GB") == enGB)
            #expect(voice.preview(for: "en-AU") == enGB)
            #expect(voice.preview(for: "de-DE") == de)
            #expect(voice.preview(for: "fr-FR") == general)
        }

        @Test func previewMissingWithoutURLs() {
            let onlyGerman = ElevenLabsVoice(id: "v", name: "V", traits: "", persona: nil, previews: [
                .init(url: URL(string: "https://cdn.example/de.mp3")!, language: "de"),
            ])
            #expect(onlyGerman.preview(for: "en-US") == nil)
            #expect(ElevenLabsVoice(id: "v", name: "V", traits: "", persona: nil, previews: []).preview(for: "en-US") == nil)
        }

        @Test func personaFromLabels() {
            #expect(VoicePersona(genderLabel: "Female", ageLabel: "middle aged") == VoicePersona(gender: .female, age: .middleAged))
            #expect(VoicePersona(genderLabel: "male", ageLabel: "old") == VoicePersona(gender: .male, age: .old))
            #expect(VoicePersona(genderLabel: "female", ageLabel: "young") == VoicePersona(gender: .female, age: .young))
            #expect(VoicePersona(genderLabel: "male", ageLabel: nil) == VoicePersona(gender: .male, age: .middleAged))
            #expect(VoicePersona(genderLabel: "neutral", ageLabel: "young") == nil)
            #expect(VoicePersona(genderLabel: nil, ageLabel: "young") == nil)
        }

        @Test func addLibraryVoiceFindsOwnerAndAdds() async throws {
            let client = ElevenLabsClient(apiKey: "xi-test", session: StubURLProtocol.session { request in
                let body = request.url?.path == "/v1/shared-voices"
                    ? #"{"voices":[{"public_owner_id":"o1","voice_id":"lib10","name":"Near"},{"public_owner_id":"o2","voice_id":"lib1","name":"Lib Voice"}],"has_more":false}"#
                    : #"{"voice_id":"added1"}"#
                return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            })
            #expect(try await client.addLibraryVoice(id: "lib1") == "added1")
            let requests = StubURLProtocol.requests
            #expect(requests.map { $0.url?.absoluteString } == [
                "https://api.elevenlabs.io/v1/shared-voices?search=lib1&page_size=100",
                "https://api.elevenlabs.io/v1/voices/add/o2/lib1",
            ])
            #expect(requests.map { $0.value(forHTTPHeaderField: "xi-api-key") } == ["xi-test", "xi-test"])
            #expect(requests.last?.httpMethod == "POST")
            let body = try #require(requests.last?.httpBody)
            #expect(try JSONSerialization.jsonObject(with: body) as? [String: String] == ["new_name": "Lib Voice"])
        }

        @Test func addLibraryVoiceReturnsNilWithoutExactMatch() async throws {
            let body = #"{"voices":[{"public_owner_id":"o1","voice_id":"lib10","name":"Near"}],"has_more":false}"#
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session(handler: reply(200, Data(body.utf8))))
            #expect(try await client.addLibraryVoice(id: "lib1") == nil)
            #expect(StubURLProtocol.requests.count == 1)
        }

        @Test func addLibraryVoiceThrowsWhenAddFails() async {
            let limit = #"{"detail":{"status":"voice_limit_reached","message":"You have reached your maximum amount of custom voices"}}"#
            let client = ElevenLabsClient(apiKey: "k", session: StubURLProtocol.session { request in
                let found = request.url?.path == "/v1/shared-voices"
                let body = found ? #"{"voices":[{"public_owner_id":"o","voice_id":"lib1","name":"L"}]}"# : limit
                return (HTTPURLResponse(url: request.url!, statusCode: found ? 200 : 400, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            })
            await #expect(throws: ElevenLabsError.http(status: 400, body: limit)) { try await client.addLibraryVoice(id: "lib1") }
        }

        @Test func errorDetail() {
            #expect(ElevenLabsError.http(status: 400, body: #"{"detail":{"status":"x","message":"Slots are full"}}"#).detail == "Slots are full")
            #expect(ElevenLabsError.http(status: 404, body: #"{"detail":"Voice not found"}"#).detail == "Voice not found")
            #expect(ElevenLabsError.http(status: 500, body: "oops").detail == nil)
            #expect(ElevenLabsError.socket("closed").detail == nil)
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
