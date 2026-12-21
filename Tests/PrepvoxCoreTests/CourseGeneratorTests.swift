import Foundation
import Testing
@testable import PrepvoxCore

extension NetworkTests {
    @Suite struct CourseGeneratorTests {
        private func generator(_ json: String) throws -> CourseGenerator {
            let body = try anthropicStream([json])
            let session = StubURLProtocol.session { reply(200, body, url: $0.url!) }
            return CourseGenerator(client: AnthropicClient(apiKey: "sk-test", session: session, sleep: { _ in }), model: ModelChoice(provider: .anthropic, model: "claude-opus-5-5", effort: .high))
        }

        @Test func lessonPlanSanitizesCardsAndDropsCardsOutsideTheory() async throws {
            let json = #"{"blocks":[{"title":"Rule","goal":"g","minutes":10,"sample_questions":[],"kind":"theory","card":"<p onclick=\"x()\">Regel</p><script>x()</script>"},{"title":"Drill","goal":"g","minutes":10,"sample_questions":[],"kind":"practice","card":"<p>stray</p>"},{"title":"Empty","goal":"g","minutes":5,"sample_questions":[],"kind":"theory","card":""}],"opening_line":"Hallo"}"#
            let plan = try await generator(json).lessonPlan(course: makeCourse(), lesson: 1)
            #expect(plan.blocks.map { $0.card?.replacingOccurrences(of: "\n", with: "") } == ["<p>Regel</p>", nil, nil])
            #expect(plan.blocks.first?.kind == .theory)
            let request = try #require(StubURLProtocol.requests.first)
            let body = try jsonObject(request.httpBody)
            #expect(body["model"] as? String == "claude-opus-5-5")
            #expect(body["stream"] as? Bool == true)
            let messages = try #require(body["messages"] as? [[String: Any]])
            #expect((messages.first?["content"] as? String)?.contains("<student_profile>") == true)
        }

        @Test func reviewDropsItemsForUnknownTurns() async throws {
            let json = #"{"report":{"summary":"s","strengths":[],"items":[{"turn_id":1,"quote":"q","category":"grammar","issue":"i","better_version":"b","explanation":"e"},{"turn_id":9,"quote":"q","category":"grammar","issue":"i","better_version":"b","explanation":"e"}],"focus_areas":[]},"lesson_summary":"ls","profile":{"difficulties":[],"mastered_topics":[],"interests":[]},"upcoming_lessons":[],"plan_change":"pc"}"#
            let session = Interview(id: UUID(), createdAt: Date(), setup: InterviewSetup(title: "", vacancy: "", resume: "", interviewLanguage: "de-DE", nativeLanguage: "ru", durationMinutes: 30),
                                    status: .finished, plan: nil,
                                    turns: [Turn(id: 1, speaker: .candidate, text: "Ich habe gegangen", translation: nil, startedAt: 0, endedAt: 2, interrupted: false, audioFile: nil, words: nil, timings: nil)],
                                    report: nil)
            let review = try await generator(json).reviewLesson(course: makeCourse(), session: session, lesson: 1)
            #expect(review.report.items.map(\.turnId) == [1])
            let request = try #require(StubURLProtocol.requests.first)
            let body = try jsonObject(request.httpBody)
            #expect(body["max_tokens"] as? Int == 32000)
        }
    }
}
