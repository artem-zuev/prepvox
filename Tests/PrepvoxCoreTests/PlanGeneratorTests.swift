import Foundation
import Testing
@testable import PrepvoxCore

private let setup = InterviewSetup(title: "T", vacancy: "VAC", resume: "RES", interviewLanguage: "de-DE", nativeLanguage: "ru", durationMinutes: 45)

private let samplePlan = InterviewPlan(
    blocks: [PlanBlock(title: "Intro", goal: "Warm up", minutes: 5, sampleQuestions: ["Who are you?"])],
    openingLine: "Hello there"
)

private let planJSON = #"{"blocks":[{"title":"Intro","goal":"Warm up","minutes":5,"sample_questions":["Who are you?"]}],"opening_line":"Hello there"}"#

extension NetworkTests {
    @Suite struct PlanGeneratorTests {
        private func generator(text: String) throws -> PlanGenerator {
            let body = try anthropicStream([text])
            let session = StubURLProtocol.session { reply(200, body, url: $0.url!) }
            return PlanGenerator(client: AnthropicClient(apiKey: "sk-test", session: session, sleep: { _ in }))
        }

        @Test func planRequestShape() async throws {
            var settings = AppSettings()
            settings.interviewerPrompt = ""
            _ = try await generator(text: planJSON).makePlan(setup: setup, settings: settings)
            let request = try #require(StubURLProtocol.requests.first)
            let json = try jsonObject(request.httpBody)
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
