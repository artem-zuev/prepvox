import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct LessonReviewTests {
    private func review(difficulties: [Difficulty]) -> LessonReview {
        LessonReview(
            report: FeedbackReport(summary: "s", strengths: [], items: [], focusAreas: []),
            lessonSummary: "Covered Perfekt",
            profile: StudentProfile(difficulties: difficulties, masteredTopics: ["Präsens", "Perfekt"], interests: ["cycling"]),
            upcomingLessons: [makeOutline("Perfekt again"), makeOutline("Präteritum")],
            planChange: "Repeat Perfekt"
        )
    }

    @Test func applyingTwiceEqualsApplyingOnce() {
        let course = makeCourse()
        let sessionId = UUID()
        let reviewed = review(difficulties: [makeDifficulty("haben vs sein", status: .practicing)])
        let once = course.applying(reviewed, lesson: 1, sessionId: sessionId)
        let twice = once.applying(reviewed, lesson: 1, sessionId: sessionId)
        #expect(twice == once)
        #expect(once.lessons == [LessonRecord(number: 1, sessionId: sessionId, summary: "Covered Perfekt", planChange: "Repeat Perfekt")])
        #expect(once.plan?.upcomingLessons.first?.topic == "Perfekt again")
        #expect(once.profile.difficulties.first?.status == .practicing)
        #expect(once.nextLesson == 2)
    }

    @Test func moduleGoalsDoNotChange() {
        let course = makeCourse()
        let updated = course.applying(review(difficulties: []), lesson: 1, sessionId: UUID())
        #expect(updated.plan?.modules == course.plan?.modules)
        #expect(updated.plan?.goal == course.plan?.goal)
    }

    @Test func keepsDifficultiesTheReviewDropped() {
        let updated = makeCourse().applying(review(difficulties: [makeDifficulty("dative")]), lesson: 1, sessionId: UUID())
        #expect(updated.profile.difficulties.map(\.item) == ["dative", "haben vs sein"])
    }

    @Test func decodesReviewAndSchemaHasNoTechnicalCategory() throws {
        let json = #"{"report":{"summary":"s","strengths":[],"items":[{"turn_id":2,"quote":"q","category":"grammar","issue":"i","better_version":"b","explanation":"e"}],"focus_areas":[]},"lesson_summary":"ls","profile":{"difficulties":[{"item":"dative","status":"new","last_lesson":1,"context":"c","example":"e"}],"mastered_topics":[],"interests":[]},"upcoming_lessons":[],"plan_change":"pc"}"#
        let decoded = try decode(LessonReview.self, json)
        #expect(decoded.profile.difficulties.first?.lastLesson == 1)
        #expect(decoded.planChange == "pc")
        let text = try schemaText(LessonReview.jsonSchema)
        #expect(!text.contains("technical"))
        #expect(text.contains("possible_pronunciation"))
        #expect(try schemaText(FeedbackReport.jsonSchema).contains("technical"))
    }

    @Test func lastLessonAsksForNoUpcomingLessons() {
        var course = makeCourse()
        course.setup.weeks = 1
        let session = Interview(id: UUID(), createdAt: Date(), setup: InterviewSetup(title: "", vacancy: "", resume: "", interviewLanguage: "de-DE", nativeLanguage: "ru", durationMinutes: 30),
                                status: .finished, plan: nil, turns: [], report: nil)
        let metrics = FluencyMetrics.compute(turns: [], language: "de-DE")
        #expect(Prompts.lessonReviewInstruction(course: course, session: session, lesson: 2, metrics: metrics).contains("return an empty list"))
        #expect(Prompts.lessonReviewInstruction(course: course, session: session, lesson: 1, metrics: metrics).contains("starting with lesson 2"))
    }
}
