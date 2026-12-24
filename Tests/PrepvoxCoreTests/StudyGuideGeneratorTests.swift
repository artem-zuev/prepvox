import Foundation
import Testing
@testable import PrepvoxCore

private actor ProgressRecorder {
    private(set) var counts: [Int] = []
    func record(_ count: Int) { counts.append(count) }
}

extension NetworkTests {
    @Suite struct StudyGuideGeneratorTests {
        private func generator(body: String) -> StudyGuideGenerator {
            let session = StubURLProtocol.session { reply(200, body, url: $0.url!) }
            return StudyGuideGenerator(client: AnthropicClient(apiKey: "sk-test", session: session, sleep: { _ in }))
        }

        private func write(body: String, settings: AppSettings = AppSettings()) async throws -> String {
            try await generator(body: body).write(interview: feedbackInterview, report: studyGuideReport, settings: settings)
        }

        @Test func requestShape() async throws {
            _ = try await write(body: anthropicStream(["# Guide"]))
            let json = try jsonObject(try #require(StubURLProtocol.requests.first).httpBody)
            #expect(json["model"] as? String == "claude-opus-5-5")
            #expect(json["max_tokens"] as? Int == 64000)
            #expect(json["stream"] as? Bool == true)
            #expect(json["system"] as? String == Prompts.studyGuideSystem)
            let output = try #require(json["output_config"] as? [String: Any])
            #expect(output["effort"] as? String == "high")
            #expect(output["format"] == nil)
            let messages = try #require(json["messages"] as? [[String: Any]])
            #expect(messages.count == 1)
            #expect(messages.first?["content"] as? String == Prompts.studyGuideInstruction(interview: feedbackInterview, report: studyGuideReport))
        }

        @Test func sonnetRoleKeepsThinking() async throws {
            var settings = AppSettings()
            settings.backgroundModel = ModelChoice(provider: .anthropic, model: "claude-sonnet-5-5", effort: .medium)
            _ = try await write(body: anthropicStream(["# Guide"]), settings: settings)
            let json = try jsonObject(try #require(StubURLProtocol.requests.first).httpBody)
            #expect(json["model"] as? String == "claude-sonnet-5-5")
            #expect((json["output_config"] as? [String: Any])?["effort"] as? String == "medium")
            #expect(json["thinking"] == nil)
        }

        @Test func joinsChunksAndReportsWords() async throws {
            let recorder = ProgressRecorder()
            let guide = try await generator(body: anthropicStream(["\n# Gu", "ide\n\n| Тема |", " — |\n\nacks=all ", "\n"]))
                .write(interview: feedbackInterview, report: studyGuideReport, settings: AppSettings()) { await recorder.record($0) }
            #expect(guide == "# Guide\n\n| Тема | — |\n\nacks=all \n")
            #expect(await recorder.counts == [1, 2, 3])
        }

        @Test func keepsIndentationOfTheFirstLine() async throws {
            #expect(try await write(body: anthropicStream(["\n    let x = 1\n", "    let y = 2\n\n"])) == "    let x = 1\n    let y = 2\n")
        }

        @Test(arguments: [("max_tokens", LLMError.truncated), ("refusal", LLMError.refusal)])
        func unfinishedAnswerThrows(stopReason: String, error: LLMError) async throws {
            let body = try anthropicStream(["# Guide\n\nPart"], stopReason: stopReason)
            await #expect(throws: error) { _ = try await write(body: body) }
        }

        @Test func emptyAnswerThrows() async throws {
            let body = try anthropicStream([" \n", "\n"])
            await #expect(throws: LLMError.emptyResponse) { _ = try await write(body: body) }
        }

        @Test func streamWithoutStopThrows() async {
            let body = "event: x\ndata: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"# Guide\"}}\n\n"
            await #expect(throws: LLMError.incomplete) { _ = try await write(body: body) }
        }
    }
}
