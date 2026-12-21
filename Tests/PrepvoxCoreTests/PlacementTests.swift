import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct PlacementTests {
    @Test func decodesResult() throws {
        let result = try decode(PlacementResult.self, #"{"level":"B1","summary":"s","skills":[{"skill":"grammar","strengths":"a","weaknesses":"b"}]}"#)
        #expect(result.level == .b1)
        #expect(result.skills.first?.weaknesses == "b")
        #expect(result.isSupported)
    }

    @Test func belowA2IsNotSupported() throws {
        var course = makeCourse()
        course.plan = nil
        course.placement = try decode(PlacementResult.self, #"{"level":"below_A2","summary":"s","skills":[]}"#)
        #expect(course.placement?.isSupported == false)
        #expect(course.stage == .unsupported)
    }

    @Test func schemaLevelsRunFromBelowA2ToC1() throws {
        let text = try schemaText(PlacementResult.jsonSchema)
        #expect(text.contains(#"["below_A2","A2","B1","B2","C1"]"#))
        #expect(!text.contains("C2"))
    }

    @Test func stages() {
        var course = Course(id: UUID(), createdAt: Date(), setup: CourseSetup(targetLanguage: "de-DE", nativeLanguage: "ru", weeks: 1, lessonMinutes: 30))
        #expect(course.stage == .placement)
        course.placement = PlacementResult(level: .a2, summary: "", skills: [])
        #expect(course.stage == .planning)
        course.plan = CoursePlan(goal: "", modules: [], upcomingLessons: [])
        #expect(course.stage == .lessons)
        #expect(course.nextLesson == 1)
        course.lessons = [1, 2].map { LessonRecord(number: $0, sessionId: UUID(), summary: "", planChange: "") }
        #expect(course.nextLesson == 3)
        #expect(course.stage == .complete)
    }

    @Test func assessmentInstructionHasTranscriptAndNoRoundingUp() {
        let session = Interview(
            id: UUID(), createdAt: Date(), setup: InterviewSetup(title: "", vacancy: "", resume: "", interviewLanguage: "de-DE", nativeLanguage: "ru", durationMinutes: 8),
            status: .finished, plan: nil,
            turns: [Turn(id: 1, speaker: .candidate, text: "Ich wohne in Berlin", translation: nil, startedAt: 5, endedAt: 8, interrupted: false, audioFile: nil, words: nil, timings: nil)],
            report: nil, course: CourseLink(courseId: UUID(), lesson: 0))
        let text = Prompts.placementAssessmentInstruction(course: makeCourse(), session: session)
        #expect(text.contains("#1 [00:05] Student: Ich wohne in Berlin"))
        #expect(text.contains("never round up"))
        #expect(text.contains("native Russian speaker"))
    }
}
