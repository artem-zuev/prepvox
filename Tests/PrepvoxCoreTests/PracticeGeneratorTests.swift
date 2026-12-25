import Foundation
import Testing
@testable import PrepvoxCore

private func question(_ id: Int, _ text: String) -> [String: Any] {
    ["id": id, "question": text, "rubric": ["key_points": ["k"], "alternatives": [String](), "mistakes": ["m"]], "card": "### C"]
}

private func planJSON(_ topics: [[[String: Any]]]) throws -> String {
    let plan: [String: Any] = ["topics": topics.enumerated().map { ["title": "T\($0.offset + 1)", "questions": $0.element] as [String: Any] }, "opening_line": "Hello."]
    return String(decoding: try JSONSerialization.data(withJSONObject: plan), as: UTF8.self)
}

extension NetworkTests {
    @Suite struct PracticeGeneratorTests {
        private func client(_ text: String) throws -> AnthropicClient {
            let body = try anthropicStream([text])
            return AnthropicClient(apiKey: "sk-test", session: StubURLProtocol.session { reply(200, body, url: $0.url!) }, sleep: { _ in })
        }

        private func makePlan(_ text: String) async throws -> PracticePlan {
            try await PracticeGenerator(client: client(text), model: AppSettings().backgroundModel)
                .makePlan(setup: practiceSetup, source: studyGuideSource, material: "MATERIAL")
        }

        @Test func requestShape() async throws {
            _ = try await makePlan(planJSON([[question(1, "Q1?")]]))
            let json = try jsonObject(try #require(StubURLProtocol.requests.first).httpBody)
            #expect(json["model"] as? String == "claude-opus-5-5")
            #expect(json["max_tokens"] as? Int == 64000)
            #expect(json["system"] as? String == Prompts.practicePlanSystem)
            let output = try #require(json["output_config"] as? [String: Any])
            #expect(output["effort"] as? String == "high")
            #expect((output["format"] as? [String: Any])?["type"] as? String == "json_schema")
            let messages = try #require(json["messages"] as? [[String: Any]])
            #expect((messages.first?["content"] as? String)?.contains("MATERIAL") == true)
        }

        @Test func numbersQuestionsAndAsksTheFirstOneInTheOpening() async throws {
            let topics = [[question(5, "Q1?"), question(5, "Q2?")], [], [question(1, "Q3?"), question(2, "Q4?"), question(3, "Q5?"), question(4, "Q6?")]]
            let plan = try await makePlan(planJSON(topics))
            #expect(plan.topics.map(\.title) == ["T1", "T3"])
            #expect(plan.questions.map(\.id) == [1, 2, 3, 4, 5])
            #expect(plan.questions.map(\.question) == ["Q1?", "Q2?", "Q3?", "Q4?", "Q5?"])
            #expect(plan.openingLine == "Hello. Q1?")
            #expect(plan.questions.first?.rubric == PracticeRubric(keyPoints: ["k"], alternatives: [], mistakes: ["m"]))
        }

        @Test func planWithoutQuestionsIsAnError() async throws {
            let empty = try planJSON([[]])
            await #expect(throws: LLMError.emptyResponse) { _ = try await makePlan(empty) }
            await #expect(throws: LLMError.decoding("oops")) { _ = try await makePlan("oops") }
        }

        @Test func practiceReportUsesItsOwnPromptAndSchema() async throws {
            let report = #"{"summary":"S","strengths":[],"items":[],"focus_areas":["f"],"answers":[{"turn_id":2,"question":"q","rating":"partial","analysis":"a","strong_answer":"s"},{"turn_id":77,"question":"q","rating":"weak","analysis":"a","strong_answer":"s"}],"tutor_mistakes":["Turn 3 wrong"]}"#
            let result = try await FeedbackGenerator(client: client(report))
                .makeReport(interview: makePracticeInterview(attempts: makeLesson([.incorrect]).attempts), settings: AppSettings())
            #expect(result.answers?.map(\.turnId) == [2])
            #expect(result.tutorMistakes == ["Turn 3 wrong"])
            let json = try jsonObject(try #require(StubURLProtocol.requests.first).httpBody)
            let messages = try #require(json["messages"] as? [[String: Any]])
            #expect((messages.first?["content"] as? String)?.contains("<attempts>") == true)
            let format = try #require((json["output_config"] as? [String: Any])?["format"] as? [String: Any])
            let schema = try JSONSerialization.data(withJSONObject: try #require(format["schema"]))
            #expect(try jsonObject(schema) as NSDictionary == jsonObject(JSONEncoder().encode(FeedbackReport.practiceSchema)) as NSDictionary)
        }
    }
}
