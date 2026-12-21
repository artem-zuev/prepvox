import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct CoursePlanTests {
    @Test func decodesPlan() throws {
        let plan = try decode(CoursePlan.self, #"{"goal":"g","modules":[{"title":"m","goal":"mg","weeks":4,"target_level":"B2"}],"upcoming_lessons":[{"topic":"t","goal":"lg","theory_minutes":10,"practice_minutes":10,"conversation_minutes":25}]}"#)
        #expect(plan.modules.first?.targetLevel == .b2)
        #expect(plan.upcomingLessons.first?.conversationMinutes == 25)
    }

    @Test func lessonCountFollowsCourseLength() {
        let course = makeCourse()
        #expect(course.setup.lessonCount == 52)
        #expect(Prompts.coursePlanInstruction(course: course).contains("26-week course of 52 lessons"))
    }

    @Test func moduleLessonRanges() throws {
        let plan = try #require(makeCourse().plan)
        #expect(plan.lessons(ofModule: 0) == 1...8)
        #expect(plan.lessons(ofModule: 1) == 9...52)
        #expect(plan.moduleIndex(forLesson: 8) == 0)
        #expect(plan.moduleIndex(forLesson: 9) == 1)
        #expect(plan.moduleIndex(forLesson: 90) == 1)
    }
}
