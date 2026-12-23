import Foundation
import Testing
@testable import PrepvoxCore

private func item(_ turnId: Int) -> [String: Any] {
    ["turn_id": turnId, "quote": "q", "category": "grammar", "issue": "i", "better_version": "b", "explanation": "e"]
}

private func answer(_ turnId: Int) -> [String: Any] {
    ["turn_id": turnId, "question": "q", "rating": "partial", "analysis": "a", "strong_answer": "s"]
}

private func reportJSON(itemTurnIds: [Int], answerTurnIds: [Int] = []) throws -> String {
    let report: [String: Any] = ["summary": "S", "strengths": ["a"], "items": itemTurnIds.map(item), "focus_areas": ["f"], "answers": answerTurnIds.map(answer)]
    return String(decoding: try JSONSerialization.data(withJSONObject: report), as: UTF8.self)
}

extension NetworkTests {
    @Suite struct FeedbackGeneratorTests {
        private func generator(body: String) -> FeedbackGenerator {
            let session = StubURLProtocol.session { reply(200, body, url: $0.url!) }
            return FeedbackGenerator(client: AnthropicClient(apiKey: "sk-test", session: session, sleep: { _ in }))
        }

        @Test func requestShape() async throws {
            let body = try anthropicStream([reportJSON(itemTurnIds: [2])])
            _ = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            let request = try #require(StubURLProtocol.requests.first)
            let json = try jsonObject(request.httpBody)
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
            let body = try anthropicStream([String(full[..<cut]), String(full[cut...])])
            let report = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            #expect(report.summary == "S")
            #expect(report.items.map(\.turnId) == [2])
            #expect(report.focusAreas == ["f"])
        }

        @Test func dropsAnswersThatDoNotPointAtCandidateTurns() async throws {
            let body = try anthropicStream([reportJSON(itemTurnIds: [], answerTurnIds: [2, 1, 4, 99])])
            let report = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            #expect(report.answers?.map(\.turnId) == [2, 4])
            #expect(report.answers?.first == AnswerReview(turnId: 2, question: "q", rating: .partial, analysis: "a", strongAnswer: "s"))
        }

        @Test func nativeLanguageInterviewUsesNativeLanguageSchema() async throws {
            var interview = feedbackInterview
            interview.setup.interviewLanguage = "ru-RU"
            _ = try await generator(body: try anthropicStream([reportJSON(itemTurnIds: [])])).makeReport(interview: interview, settings: AppSettings())
            let json = try jsonObject(try #require(StubURLProtocol.requests.first).httpBody)
            let format = try #require((json["output_config"] as? [String: Any])?["format"] as? [String: Any])
            let schema = try JSONSerialization.data(withJSONObject: try #require(format["schema"]))
            #expect(try jsonObject(schema) as NSDictionary == jsonObject(JSONEncoder().encode(FeedbackReport.nativeLanguageSchema)) as NSDictionary)
        }

        @Test func refusalThrows() async throws {
            let body = try anthropicStream([], stopReason: "refusal")
            await #expect(throws: LLMError.refusal) {
                _ = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            }
        }

        @Test func badJSONThrowsDecoding() async throws {
            let body = try anthropicStream(["oops"])
            await #expect(throws: LLMError.decoding("oops")) {
                _ = try await generator(body: body).makeReport(interview: feedbackInterview, settings: AppSettings())
            }
        }
    }
}
