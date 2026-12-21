import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct LessonPlanTests {
    @Test func lessonSchemaAddsKindAndCard() throws {
        let data = try JSONEncoder().encode(InterviewPlan.lessonSchema)
        let root = try jsonObject(data)
        let blocks = try #require((root["properties"] as? [String: Any])?["blocks"] as? [String: Any])
        let items = try #require(blocks["items"] as? [String: Any])
        #expect(Set(items["required"] as? [String] ?? []) == ["title", "goal", "minutes", "sample_questions", "kind", "card"])
        #expect(items["additionalProperties"] as? Bool == false)
    }

    @Test func interviewPlanEncodingIsUnchanged() throws {
        let plan = InterviewPlan(blocks: [PlanBlock(title: "Intro", goal: "g", minutes: 5, sampleQuestions: [])], openingLine: "Hi")
        let text = String(decoding: try JSONEncoder().encode(plan), as: UTF8.self)
        #expect(!text.contains("kind"))
        #expect(!text.contains("card"))
    }

    private let lessonPlan = InterviewPlan(blocks: [
        PlanBlock(title: "Warm-up", goal: "", minutes: 5, sampleQuestions: [], kind: .conversation),
        PlanBlock(title: "Perfekt", goal: "", minutes: 10, sampleQuestions: [], kind: .theory, card: "A"),
        PlanBlock(title: "Drill", goal: "", minutes: 10, sampleQuestions: [], kind: .practice),
        PlanBlock(title: "Präteritum", goal: "", minutes: 5, sampleQuestions: [], kind: .theory, card: "B"),
        PlanBlock(title: "Talk", goal: "", minutes: 10, sampleQuestions: [], kind: .conversation),
    ], openingLine: "Hallo")

    @Test func cardFollowsTheClock() {
        #expect(lessonPlan.cardBlocks == [1, 3])
        #expect(lessonPlan.cardIndex(at: 0) == 0)
        #expect(lessonPlan.cardIndex(at: 6 * 60) == 0)
        #expect(lessonPlan.cardIndex(at: 16 * 60) == 0)
        #expect(lessonPlan.cardIndex(at: 26 * 60) == 1)
        #expect(lessonPlan.cardIndex(at: 60 * 60) == 1)
    }

    @Test func noCards() {
        let plan = InterviewPlan(blocks: [PlanBlock(title: "Talk", goal: "", minutes: 10, sampleQuestions: [])], openingLine: "")
        #expect(plan.cardIndex(at: 0) == nil)
    }

    @Test func clockNamesTheCurrentBlock() {
        let note = InterviewClock(plan: lessonPlan, durationMinutes: 40, mode: .lesson).note(elapsed: 26 * 60)
        #expect(note.text.contains("Current plan block: Präteritum."))
    }
}
