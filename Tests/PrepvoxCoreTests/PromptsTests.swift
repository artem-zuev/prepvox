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
        let root = try jsonObject(data)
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
