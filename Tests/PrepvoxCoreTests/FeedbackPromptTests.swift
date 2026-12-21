import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct FeedbackPromptTests {
    @Test func feedbackSchemaIsStrict() throws {
        let data = try JSONEncoder().encode(FeedbackReport.jsonSchema)
        let root = try jsonObject(data)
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
