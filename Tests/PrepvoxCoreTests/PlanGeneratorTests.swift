import Foundation
import Testing
@testable import PrepvoxCore

private let setup = InterviewSetup(title: "T", vacancy: "VAC", resume: "RES", interviewLanguage: "de-DE", nativeLanguage: "ru", durationMinutes: 45)

private let samplePlan = InterviewPlan(
    blocks: [PlanBlock(title: "Intro", goal: "Warm up", minutes: 5, sampleQuestions: ["Who are you?"])],
    openingLine: "Hello there"
)

private let sortedPlanJSON = #"{"blocks":[{"goal":"Warm up","minutes":5,"sample_questions":["Who are you?"],"title":"Intro"}],"opening_line":"Hello there"}"#

@Suite struct PromptsTests {
    @Test func interviewerFallsBackToDefault() {
        #expect(Prompts.interviewer("  \n") == Prompts.defaultInterviewer)
        #expect(Prompts.interviewer("Custom") == "Custom")
    }

    @Test func languageNameIsEnglish() {
        #expect(Prompts.languageName("de-DE").contains("German"))
    }

    @Test func planInstructionMentionsDurationLanguageAndInputs() {
        let text = Prompts.planInstruction(setup: setup)
        #expect(text.contains("45-minute"))
        #expect(text.contains("German"))
        #expect(text.contains("<vacancy>\nVAC\n</vacancy>"))
        #expect(text.contains("<resume>\nRES\n</resume>"))
        #expect(text.contains("text-to-speech"))
    }

    @Test func interviewSystemContainsRulesAndPlan() {
        var english = setup
        english.interviewLanguage = "en-US"
        let text = Prompts.interviewSystem(basePrompt: "BASE", setup: english, plan: samplePlan)
        #expect(text.contains("BASE"))
        #expect(text.contains("Speak only English (United States)"))
        #expect(text.contains("\"opening_line\""))
        #expect(text.contains("<plan>\n\(sortedPlanJSON)\n</plan>"))
        #expect(text.contains("<time>"))
        #expect(text.contains("[interrupted by the candidate]"))
    }

    @Test func interviewSystemFallsBackToDefaultPrompt() {
        let text = Prompts.interviewSystem(basePrompt: "  ", setup: setup, plan: samplePlan)
        #expect(text.hasPrefix(Prompts.defaultInterviewer))
    }

    @Test func schemaIsStrictAndHasNoNumericLimits() throws {
        let data = try JSONEncoder().encode(InterviewPlan.jsonSchema)
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["additionalProperties"] as? Bool == false)
        #expect(root["required"] as? [String] == ["blocks", "opening_line"])
        let properties = try #require(root["properties"] as? [String: Any])
        let blocks = try #require(properties["blocks"] as? [String: Any])
        let items = try #require(blocks["items"] as? [String: Any])
        let itemProperties = try #require(items["properties"] as? [String: Any])
        let minutes = try #require(itemProperties["minutes"] as? [String: Any])
        #expect(minutes["type"] as? String == "integer")
        #expect(items["additionalProperties"] as? Bool == false)
        #expect(items["required"] as? [String] == ["title", "goal", "minutes", "sample_questions"])
        let text = try #require(String(data: data, encoding: .utf8))
        for word in ["minimum", "maximum", "minItems", "maxItems", "minLength", "maxLength"] {
            #expect(!text.contains(word))
        }
    }
}

private let planJSON = #"{"blocks":[{"title":"Intro","goal":"Warm up","minutes":5,"sample_questions":["Who are you?"]}],"opening_line":"Hello there"}"#

private func responseBody(text: String) throws -> String {
    func event(_ payload: [String: Any]) throws -> String {
        "data: " + String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self) + "\n\n"
    }
    return try event(["type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": text]])
        + event(["type": "message_delta", "delta": ["stop_reason": "end_turn"]])
}

extension NetworkTests {
    @Suite struct PlanGeneratorTests {
        private func generator(text: String) throws -> PlanGenerator {
            let body = try responseBody(text: text)
            let session = StubURLProtocol.session { request in
                (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
            return PlanGenerator(client: ClaudeClient(apiKey: "sk-test", session: session, sleep: { _ in }))
        }

        @Test func planRequestShape() async throws {
            var settings = AppSettings()
            settings.interviewerPrompt = ""
            _ = try await generator(text: planJSON).makePlan(setup: setup, settings: settings)
            let request = try #require(StubURLProtocol.requests.first)
            let data = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(json["model"] as? String == "claude-opus-5-5")
            #expect(json["stream"] as? Bool == true)
            #expect(json["max_tokens"] as? Int == 16000)
            #expect(json["system"] as? String == Prompts.defaultInterviewer)
            let output = try #require(json["output_config"] as? [String: Any])
            #expect(output["effort"] as? String == "high")
            let format = try #require(output["format"] as? [String: Any])
            #expect(format["type"] as? String == "json_schema")
            #expect(format["schema"] != nil)
            let messages = try #require(json["messages"] as? [[String: Any]])
            #expect(messages.count == 1)
            #expect((messages[0]["content"] as? String)?.contains("<vacancy>") == true)
        }

        @Test func decodesPlanFromResponse() async throws {
            let plan = try await generator(text: planJSON).makePlan(setup: setup, settings: AppSettings())
            #expect(plan == samplePlan)
        }

        @Test func throwsDecodingOnBadJSON() async throws {
            await #expect(throws: LLMError.decoding("oops")) {
                _ = try await generator(text: "oops").makePlan(setup: setup, settings: AppSettings())
            }
        }
    }
}
