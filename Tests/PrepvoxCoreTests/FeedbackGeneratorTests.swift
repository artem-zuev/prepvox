import Foundation
import Testing
@testable import PrepvoxCore

private let feedbackSetup = InterviewSetup(title: "T", vacancy: "VAC", resume: "RES", interviewLanguage: "en-US", nativeLanguage: "ru", durationMinutes: 30)

private func makeTurn(_ id: Int, _ speaker: Speaker, _ text: String, at start: TimeInterval, interrupted: Bool = false, words: [TimedWord]? = nil) -> Turn {
    Turn(id: id, speaker: speaker, text: text, translation: nil, startedAt: start, endedAt: start + 5, interrupted: interrupted, audioFile: nil, words: words, timings: nil)
}

private let feedbackInterview = Interview(
    id: UUID(),
    createdAt: Date(timeIntervalSince1970: 0),
    setup: feedbackSetup,
    status: .finished,
    plan: nil,
    turns: [
        makeTurn(1, .interviewer, "Tell me about yourself", at: 0, interrupted: true),
        makeTurn(2, .candidate, "Um, I worked with Kafka", at: 20, words: [
            TimedWord(text: "Um", start: 20, end: 21, confidence: 0.9),
            TimedWord(text: "Kafka", start: 21, end: 22, confidence: 0.2),
        ]),
        makeTurn(3, .interviewer, "", at: 30),
        makeTurn(4, .candidate, "Fine", at: 65),
    ],
    report: nil
)

private func item(_ turnId: Int) -> [String: Any] {
    ["turn_id": turnId, "quote": "q", "category": "grammar", "issue": "i", "better_version": "b", "explanation": "e"]
}

private func reportJSON(itemTurnIds: [Int]) throws -> String {
    let report: [String: Any] = ["summary": "S", "strengths": ["a"], "items": itemTurnIds.map(item), "focus_areas": ["f"]]
    return String(decoding: try JSONSerialization.data(withJSONObject: report), as: UTF8.self)
}

private func sseBody(deltas: [String], stopReason: String = "end_turn") throws -> String {
    func event(_ payload: [String: Any]) throws -> String {
        "event: x\ndata: " + String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self) + "\n\n"
    }
    var body = try event(["type": "message_start", "message": [String: Any]()])
    for delta in deltas {
        body += try event(["type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": delta]])
    }
    body += try event(["type": "message_delta", "delta": ["stop_reason": stopReason]])
    body += try event(["type": "message_stop"])
    return body
}

@Suite struct FeedbackPromptTests {
    @Test func feedbackSchemaIsStrict() throws {
        let data = try JSONEncoder().encode(FeedbackReport.jsonSchema)
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["additionalProperties"] as? Bool == false)
        #expect(Set(root["required"] as? [String] ?? []) == ["summary", "strengths", "items", "focus_areas"])
        let properties = try #require(root["properties"] as? [String: Any])
        let items = try #require((properties["items"] as? [String: Any])?["items"] as? [String: Any])
        #expect(items["additionalProperties"] as? Bool == false)
        #expect(Set(items["required"] as? [String] ?? []) == ["turn_id", "quote", "category", "issue", "better_version", "explanation"])
        let itemProperties = try #require(items["properties"] as? [String: Any])
        #expect((itemProperties["turn_id"] as? [String: Any])?["type"] as? String == "integer")
        let category = try #require(itemProperties["category"] as? [String: Any])
        #expect(Set(category["enum"] as? [String] ?? []) == ["grammar", "wording", "vocabulary", "technical", "fluency", "possible_pronunciation"])
        #expect((category["enum"] as? [String])?.count == 6)
        let text = String(decoding: data, as: UTF8.self)
        for word in ["minimum", "maximum", "minItems", "maxItems", "minLength", "maxLength"] {
            #expect(!text.contains(word))
        }
    }

    @Test func instructionContainsTranscriptAndMetrics() {
        let metrics = FluencyMetrics.compute(turns: feedbackInterview.turns)
        let text = Prompts.feedbackInstruction(interview: feedbackInterview, metrics: metrics)
        #expect(text.contains("native Russian speaker practicing a job interview in English (United States)"))
        #expect(text.contains("#1 [00:00] Interviewer: Tell me about yourself (interrupted)"))
        #expect(text.contains("#2 [00:20] Candidate: Um, I worked with Kafka"))
        #expect(text.contains("#4 [01:05] Candidate: Fine"))
        #expect(!text.contains("#3 "))
        #expect(text.contains("- Words per minute: 60"))
        #expect(text.contains("- Pauses longer than two seconds: 0"))
        #expect(text.contains("- Filler words: um ×1"))
        #expect(text.contains("- Words the speech recognizer was unsure about: kafka"))
        #expect(text.contains("<plan>\nNo plan\n</plan>"))
        #expect(text.contains("<vacancy>\nVAC\n</vacancy>"))
    }
}

extension NetworkTests {
    @Suite struct FeedbackGeneratorTests {
        private func generator(body: String) -> FeedbackGenerator {
            let session = StubURLProtocol.session { request in
                (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
            return FeedbackGenerator(client: ClaudeClient(apiKey: "sk-test", session: session, sleep: { _ in }))
        }

        @Test func requestShape() async throws {
            let body = try sseBody(deltas: [reportJSON(itemTurnIds: [2])])
            _ = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            let request = try #require(StubURLProtocol.requests.first)
            let data = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(json["model"] as? String == "claude-opus-5-5")
            #expect(json["stream"] as? Bool == true)
            #expect(json["max_tokens"] as? Int == 32000)
            #expect(json["system"] as? String == Prompts.feedbackSystem)
            let output = try #require(json["output_config"] as? [String: Any])
            #expect(output["effort"] as? String == "high")
            let format = try #require(output["format"] as? [String: Any])
            #expect(format["type"] as? String == "json_schema")
        }

        @Test func decodesReportAndDropsUnknownTurnIds() async throws {
            let full = try reportJSON(itemTurnIds: [2, 1, 99])
            let cut = full.index(full.startIndex, offsetBy: full.count / 2)
            let body = try sseBody(deltas: [String(full[..<cut]), String(full[cut...])])
            let report = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            #expect(report.summary == "S")
            #expect(report.items.map(\.turnId) == [2])
            #expect(report.focusAreas == ["f"])
        }

        @Test func refusalThrows() async throws {
            let body = try sseBody(deltas: [], stopReason: "refusal")
            await #expect(throws: ClaudeError.refusal(nil)) {
                _ = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            }
        }

        @Test func badJSONThrowsDecoding() async throws {
            let body = try sseBody(deltas: ["oops"])
            await #expect(throws: ClaudeError.decoding("oops")) {
                _ = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            }
        }
    }
}
