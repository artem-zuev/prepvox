import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct FeedbackPromptTests {
    @Test func feedbackSchemaIsStrict() throws {
        let data = try JSONEncoder().encode(FeedbackReport.jsonSchema)
        let root = try jsonObject(data)
        #expect(root["additionalProperties"] as? Bool == false)
        #expect(Set(root["required"] as? [String] ?? []) == ["summary", "strengths", "items", "focus_areas", "answers"])
        let properties = try #require(root["properties"] as? [String: Any])
        let items = try #require((properties["items"] as? [String: Any])?["items"] as? [String: Any])
        #expect(items["additionalProperties"] as? Bool == false)
        #expect(Set(items["required"] as? [String] ?? []) == ["turn_id", "quote", "category", "issue", "better_version", "explanation"])
        let itemProperties = try #require(items["properties"] as? [String: Any])
        #expect((itemProperties["turn_id"] as? [String: Any])?["type"] as? String == "integer")
        let category = try #require(itemProperties["category"] as? [String: Any])
        #expect(Set(category["enum"] as? [String] ?? []) == ["grammar", "wording", "vocabulary", "technical", "fluency", "possible_pronunciation"])
        #expect((category["enum"] as? [String])?.count == 6)
        let answers = try #require((properties["answers"] as? [String: Any])?["items"] as? [String: Any])
        #expect(answers["additionalProperties"] as? Bool == false)
        #expect(Set(answers["required"] as? [String] ?? []) == ["turn_id", "question", "rating", "analysis", "strong_answer"])
        let answerProperties = try #require(answers["properties"] as? [String: Any])
        #expect((answerProperties["turn_id"] as? [String: Any])?["type"] as? String == "integer")
        #expect((answerProperties["rating"] as? [String: Any])?["enum"] as? [String] == ["strong", "partial", "weak", "incorrect"])
        let text = String(decoding: data, as: UTF8.self)
        for word in ["minimum", "maximum", "minItems", "maxItems", "minLength", "maxLength"] {
            #expect(!text.contains(word))
        }
    }

    @Test func nativeLanguageSchemaKeepsOnlyContentCategories() throws {
        let root = try jsonObject(JSONEncoder().encode(FeedbackReport.nativeLanguageSchema))
        #expect(Set(root["required"] as? [String] ?? []) == ["summary", "strengths", "items", "focus_areas", "answers"])
        let properties = try #require(root["properties"] as? [String: Any])
        let items = try #require((properties["items"] as? [String: Any])?["items"] as? [String: Any])
        let category = try #require((items["properties"] as? [String: Any])?["category"] as? [String: Any])
        #expect(category["enum"] as? [String] == ["wording", "technical", "fluency"])
    }

    @Test func lessonSchemaHasNoAnswers() throws {
        #expect(!(try schemaText(FeedbackReport.lessonSchema)).contains("answers"))
        #expect(!(try schemaText(LessonReview.jsonSchema)).contains("strong_answer"))
    }

    @Test func instructionAsksForAnswerReviews() {
        let metrics = FluencyMetrics.compute(turns: feedbackInterview.turns, language: feedbackInterview.setup.interviewLanguage)
        let text = Prompts.feedbackInstruction(interview: feedbackInterview, metrics: metrics)
        #expect(text.contains("- answers: a review of the answer to each substantive interviewer question"))
        #expect(text.contains("Treat follow-up questions on the same topic as part of the main question. Skip greetings, small talk and the candidate's own questions."))
        #expect(text.contains("question (the question in a few words, in English (United States))"))
        #expect(text.contains("analysis (what was right and what was missing or wrong, in Russian)"))
        #expect(text.contains("strong_answer (an example of a strong answer as the candidate would say it, in English (United States))"))
        #expect(text.contains("never invent experience the candidate did not mention"))
    }

    @Test func nativeLanguageInstructionLeavesOutLanguageFeedback() {
        var interview = feedbackInterview
        interview.setup.interviewLanguage = "ru-RU"
        let text = Prompts.feedbackInstruction(interview: interview, metrics: FluencyMetrics.compute(turns: interview.turns, language: interview.setup.interviewLanguage))
        #expect(text.contains("The candidate is practicing a job interview in Russian (Russia), their native language."))
        #expect(!text.contains("native Russian speaker"))
        #expect(text.contains("Categories: wording (unclear phrasing or a poorly structured answer); technical (incorrect or shallow technical content); fluency ("))
        #expect(text.contains("do not comment on grammar, vocabulary or pronunciation"))
        #expect(!text.contains("grammar;"))
        #expect(!text.contains("possible_pronunciation"))
        #expect(!text.contains("unsure about"))
        #expect(!text.contains("kafka"))
        #expect(text.contains("Fluency metrics computed by the app:"))
        #expect(text.contains("- answers: a review of the answer"))
    }

    @Test func instructionContainsTranscriptAndMetrics() {
        let metrics = FluencyMetrics.compute(turns: feedbackInterview.turns, language: feedbackInterview.setup.interviewLanguage)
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
