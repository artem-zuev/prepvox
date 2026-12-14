import Foundation
@testable import PrepvoxCore

func makeDifficulty(_ item: String, status: DifficultyStatus = .new, lesson: Int = 1) -> Difficulty {
    Difficulty(item: item, status: status, lastLesson: lesson, context: "ctx \(item)", example: "ex \(item)")
}

func makeOutline(_ topic: String) -> LessonOutline {
    LessonOutline(topic: topic, goal: "goal \(topic)", theoryMinutes: 10, practiceMinutes: 10, conversationMinutes: 10)
}

func makeCourse(lessonsDone: Int = 0) -> Course {
    var course = Course(
        id: UUID(), createdAt: Date(timeIntervalSince1970: 1_700_000_000),
        setup: CourseSetup(targetLanguage: "de-DE", nativeLanguage: "ru", weeks: 26, lessonMinutes: 30)
    )
    course.placement = PlacementResult(level: .b1, summary: "Solid B1", skills: [
        SkillAssessment(skill: "grammar", strengths: "word order", weaknesses: "Perfekt"),
    ])
    course.plan = CoursePlan(
        goal: "Reach B2",
        modules: [
            CourseModule(title: "Past tenses", goal: "Tell stories", weeks: 4, targetLevel: .b1),
            CourseModule(title: "Work talk", goal: "Discuss work", weeks: 22, targetLevel: .b2),
        ],
        upcomingLessons: [makeOutline("Perfekt"), makeOutline("Präteritum")]
    )
    course.profile = StudentProfile(difficulties: [makeDifficulty("haben vs sein")], masteredTopics: ["Präsens"], interests: ["cycling"])
    course.lessons = (0..<lessonsDone).map {
        LessonRecord(number: $0 + 1, sessionId: UUID(), summary: "Summary \($0 + 1)", planChange: "Change \($0 + 1)")
    }
    return course
}
