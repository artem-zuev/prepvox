import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct LessonContextTests {
    @Test func keepsOnlyThreeRecentSummariesAndTheProfile() {
        let text = Prompts.lessonContext(course: makeCourse(lessonsDone: 5), lesson: 6)
        for number in [3, 4, 5] { #expect(text.contains("Lesson \(number): Summary \(number)")) }
        for number in [1, 2] { #expect(!text.contains("Summary \(number)")) }
        #expect(text.contains("<student_profile>"))
        #expect(text.contains(#""item":"haben vs sein""#))
        #expect(text.contains("Topic: Perfekt"))
        #expect(text.contains("lesson 6 of 52"))
        #expect(text.contains("Lessons 1–8, target B1: Past tenses. Tell stories (current module)"))
        #expect(!text.contains("transcript"))
    }

    @Test func firstLesson() {
        #expect(Prompts.lessonContext(course: makeCourse(), lesson: 1).contains("This is the first lesson."))
    }

    @Test func lessonSystemHasTeachingRulesContextAndPlan() {
        let plan = InterviewPlan(blocks: [PlanBlock(title: "Rule", goal: "g", minutes: 10, sampleQuestions: [], kind: .theory, card: "<p>x</p>")], openingLine: "Hallo")
        let text = Prompts.lessonSystem(course: makeCourse(lessonsDone: 1), lesson: 2, plan: plan)
        #expect(text.contains("Speak only German"))
        #expect(text.contains("Correct mistakes gently"))
        #expect(text.contains("card on screen"))
        #expect(text.contains("Lesson 1: Summary 1"))
        #expect(text.contains(#""card":"<p>x<\/p>""#))
        #expect(text.contains("<time>"))
    }
}
