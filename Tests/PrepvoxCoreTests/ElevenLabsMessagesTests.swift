import Foundation
import Testing
@testable import PrepvoxCore

struct ElevenLabsMessagesTests {
    private func json(_ chunk: InputAudioChunk) throws -> [String: Any] {
        let data = try JSONEncoder().encode(chunk)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func decode(_ text: String) -> RealtimeSTTEvent {
        RealtimeSTTEvent.decode(Data(text.utf8))
    }

    @Test func audioChunkShape() throws {
        let object = try json(InputAudioChunk(audio: Data([1, 2, 3])))
        #expect(object.count == 4)
        #expect(object["message_type"] as? String == "input_audio_chunk")
        #expect(object["audio_base_64"] as? String == "AQID")
        #expect(object["commit"] as? Bool == false)
        #expect(object["sample_rate"] as? Int == 16_000)
    }

    @Test func commitChunkShape() throws {
        let object = try json(InputAudioChunk(audio: Data(), commit: true))
        #expect(object["message_type"] as? String == "input_audio_chunk")
        #expect(object["audio_base_64"] as? String == "")
        #expect(object["commit"] as? Bool == true)
        #expect(object["sample_rate"] as? Int == 16_000)
    }

    @Test func decodesSessionStarted() {
        #expect(decode(#"{"message_type":"session_started","session_id":"abc","config":{}}"#) == .sessionStarted)
    }

    @Test func decodesPartial() {
        #expect(decode(#"{"message_type":"partial_transcript","text":"Hello wor"}"#) == .partial("Hello wor"))
        #expect(decode(#"{"message_type":"partial_transcript","text":""}"#) == .partial(""))
    }

    @Test func decodesCommitted() {
        #expect(decode(#"{"message_type":"committed_transcript","text":"Hello world."}"#) == .committed("Hello world."))
    }

    @Test func decodesCommittedWithTimestamps() {
        let message = #"""
        {"message_type":"committed_transcript_with_timestamps","text":"Hello world","language_code":"en","words":[
          {"text":"Hello","type":"word","logprob":0,"start":0.1,"end":0.4},
          {"text":" ","type":"spacing","logprob":0,"start":0.4,"end":0.45},
          {"text":"(cough)","type":"audio_event","logprob":-0.1,"start":0.45,"end":0.5},
          {"text":"um","type":"word","logprob":-0.3},
          {"text":"world","type":"word","logprob":-0.5,"start":0.5,"end":0.9}
        ]}
        """#
        #expect(decode(message) == .committedWithTimestamps("Hello world", words: [
            TimedWord(text: "Hello", start: 0.1, end: 0.4, confidence: 1),
            TimedWord(text: "world", start: 0.5, end: 0.9, confidence: exp(-0.5)),
        ]))
    }

    @Test func decodesErrors() {
        #expect(decode(#"{"message_type":"auth_error","error":"Invalid API key"}"#) == .error("Invalid API key"))
        #expect(decode(#"{"message_type":"quota_exceeded","message":"Out of credits"}"#) == .error("Out of credits"))
        #expect(decode(#"{"message_type":"rate_limited"}"#) == .error("rate_limited"))
        #expect(decode(#"{"message_type":"input_error","error":"Bad audio"}"#) == .error("Bad audio"))
        #expect(decode(#"{"message_type":"unaccepted_terms","error":"Accept the terms"}"#) == .error("Accept the terms"))
        #expect(decode(#"{"message_type":"invalid_request"}"#) == .error("invalid_request"))
    }

    @Test func nonFatalTypesAreOther() {
        #expect(decode(#"{"message_type":"insufficient_audio_activity","error":"No audio"}"#) == .other)
        #expect(decode(#"{"message_type":"session_time_limit_exceeded","error":"Too long"}"#) == .other)
        #expect(decode(#"{"message_type":"commit_throttled","error":"Slow down"}"#) == .other)
    }

    @Test func unknownTypeIsOther() {
        #expect(decode(#"{"message_type":"something_new","text":"x"}"#) == .other)
        #expect(decode(#"{"message_type":"some_new_error"}"#) == .other)
        #expect(decode("not json") == .other)
    }
}
