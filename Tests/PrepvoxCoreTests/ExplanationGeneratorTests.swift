import Foundation
import Testing
@testable import PrepvoxCore

extension NetworkTests {
    @Suite struct ExplanationGeneratorTests {
        private let question = makeQuestion("WHY?", block: 1)

        private func explain(body: String) async throws -> StudyGuideExplanation {
            let session = StubURLProtocol.session { reply(200, body, url: $0.url!) }
            return try await ExplanationGenerator(client: AnthropicClient(apiKey: "sk-test", session: session, sleep: { _ in }))
                .explain(question, guide: "## Kafka\n\nText", explanations: [], setup: feedbackInterview.setup,
                         model: ModelChoice(provider: .anthropic, model: "claude-opus-5-5", effort: .high))
        }

        @Test func requestShape() async throws {
            _ = try await explain(body: anthropicStream(["Because"]))
            let json = try jsonObject(try #require(StubURLProtocol.requests.first).httpBody)
            #expect(json["model"] as? String == "claude-opus-5-5")
            #expect(json["max_tokens"] as? Int == 16000)
            #expect(json["system"] as? String == Prompts.explanationSystem)
            let output = try #require(json["output_config"] as? [String: Any])
            #expect(output["effort"] as? String == "high")
            #expect(output["format"] == nil)
            let messages = try #require(json["messages"] as? [[String: Any]])
            #expect(messages.count == 1)
            #expect(messages.first?["content"] as? String == Prompts.explanationInstruction(
                question, document: StudyGuideDocument("## Kafka\n\nText"), explanations: [], setup: feedbackInterview.setup))
        }

        @Test func answerKeepsItsQuestion() async throws {
            let explanation = try await explain(body: anthropicStream(["\nBeca", "use.\n\n"]))
            #expect(explanation == StudyGuideExplanation(question: question, answer: "Because.\n"))
        }

        @Test(arguments: [("max_tokens", LLMError.truncated), ("refusal", LLMError.refusal)])
        func unfinishedAnswerThrows(stopReason: String, error: LLMError) async throws {
            let body = try anthropicStream(["Part"], stopReason: stopReason)
            await #expect(throws: error) { _ = try await explain(body: body) }
        }

        @Test func emptyAnswerThrows() async throws {
            let body = try anthropicStream([" \n"])
            await #expect(throws: LLMError.emptyResponse) { _ = try await explain(body: body) }
        }
    }
}
