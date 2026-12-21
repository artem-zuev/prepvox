import Foundation

public struct CourseSetup: Codable, Equatable, Sendable {
    public static let lessonsPerWeek = 2
    public static let placementMinutes = 8

    public var targetLanguage: String
    public var nativeLanguage: String
    public var weeks: Int
    public var lessonMinutes: Int

    public var lessonCount: Int { weeks * Self.lessonsPerWeek }

    public init(targetLanguage: String, nativeLanguage: String, weeks: Int, lessonMinutes: Int) {
        self.targetLanguage = targetLanguage
        self.nativeLanguage = nativeLanguage
        self.weeks = weeks
        self.lessonMinutes = lessonMinutes
    }
}

public enum CEFRLevel: String, Codable, CaseIterable, Sendable {
    case belowA2 = "below_A2"
    case a2 = "A2", b1 = "B1", b2 = "B2", c1 = "C1", c2 = "C2"
}

public struct SkillAssessment: Codable, Equatable, Sendable {
    public var skill: String
    public var strengths: String
    public var weaknesses: String
}

public struct PlacementResult: Codable, Equatable, Sendable {
    public var level: CEFRLevel
    public var summary: String
    public var skills: [SkillAssessment]

    public var isSupported: Bool { level != .belowA2 }
}

public struct CourseModule: Codable, Equatable, Sendable {
    public var title: String
    public var goal: String
    public var weeks: Int
    public var targetLevel: CEFRLevel

    enum CodingKeys: String, CodingKey {
        case title, goal, weeks
        case targetLevel = "target_level"
    }
}

public struct LessonOutline: Codable, Equatable, Sendable {
    public var topic: String
    public var goal: String
    public var theoryMinutes: Int
    public var practiceMinutes: Int
    public var conversationMinutes: Int

    enum CodingKeys: String, CodingKey {
        case topic, goal
        case theoryMinutes = "theory_minutes"
        case practiceMinutes = "practice_minutes"
        case conversationMinutes = "conversation_minutes"
    }
}

public struct CoursePlan: Codable, Equatable, Sendable {
    public var goal: String
    public var modules: [CourseModule]
    public var upcomingLessons: [LessonOutline]

    enum CodingKeys: String, CodingKey {
        case goal, modules
        case upcomingLessons = "upcoming_lessons"
    }
}

public enum DifficultyStatus: String, Codable, Sendable { case new, practicing, mastered }

public struct Difficulty: Codable, Equatable, Sendable {
    public var item: String
    public var status: DifficultyStatus
    public var lastLesson: Int
    public var context: String
    public var example: String

    enum CodingKeys: String, CodingKey {
        case item, status, context, example
        case lastLesson = "last_lesson"
    }
}

public struct StudentProfile: Codable, Equatable, Sendable {
    public var difficulties: [Difficulty] = []
    public var masteredTopics: [String] = []
    public var interests: [String] = []

    enum CodingKeys: String, CodingKey {
        case difficulties, interests
        case masteredTopics = "mastered_topics"
    }
}

public struct LessonRecord: Codable, Equatable, Sendable {
    public var number: Int
    public var sessionId: UUID
    public var summary: String
    public var planChange: String
}

public struct Course: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String?
    public var createdAt: Date
    public var setup: CourseSetup
    public var placement: PlacementResult?
    public var plan: CoursePlan?
    public var profile: StudentProfile
    public var lessons: [LessonRecord]
    public var display: SessionDisplay?

    public init(id: UUID, createdAt: Date, setup: CourseSetup) {
        self.id = id
        self.createdAt = createdAt
        self.setup = setup
        profile = StudentProfile()
        lessons = []
    }

    public var nextLesson: Int { (lessons.map(\.number).max() ?? 0) + 1 }
}

public struct CourseLink: Codable, Equatable, Sendable {
    public var courseId: UUID
    public var lesson: Int

    public init(courseId: UUID, lesson: Int) {
        self.courseId = courseId
        self.lesson = lesson
    }
}

public enum SessionMode: Equatable, Sendable { case interview, placement, lesson }

extension Interview {
    public var mode: SessionMode {
        switch course?.lesson {
        case nil: .interview
        case 0: .placement
        default: .lesson
        }
    }
}

public enum CourseStage: Equatable, Sendable { case placement, unsupported, planning, lessons, complete }

extension Course {
    public var stage: CourseStage {
        guard let placement else { return .placement }
        guard placement.isSupported else { return .unsupported }
        guard plan != nil else { return .planning }
        return nextLesson > setup.lessonCount ? .complete : .lessons
    }

    public func applying(_ review: LessonReview, lesson: Int, sessionId: UUID) -> Course {
        guard !lessons.contains(where: { $0.number == lesson || $0.sessionId == sessionId }) else { return self }
        var course = self
        let dropped = profile.difficulties.filter { old in !review.profile.difficulties.contains { $0.item == old.item } }
        course.profile = review.profile
        course.profile.difficulties += dropped
        course.plan?.upcomingLessons = review.upcomingLessons
        course.lessons.append(LessonRecord(number: lesson, sessionId: sessionId, summary: review.lessonSummary, planChange: review.planChange))
        return course
    }
}

extension CoursePlan {
    public func lessons(ofModule index: Int) -> ClosedRange<Int> {
        let start = modules[..<index].reduce(0) { $0 + $1.weeks } * CourseSetup.lessonsPerWeek + 1
        return start...max(start, start + modules[index].weeks * CourseSetup.lessonsPerWeek - 1)
    }

    public func moduleIndex(forLesson lesson: Int) -> Int? {
        modules.indices.first { lessons(ofModule: $0).upperBound >= lesson } ?? modules.indices.last
    }
}

public struct LessonReview: Codable, Equatable, Sendable {
    public var report: FeedbackReport
    public var lessonSummary: String
    public var profile: StudentProfile
    public var upcomingLessons: [LessonOutline]
    public var planChange: String

    enum CodingKeys: String, CodingKey {
        case report, profile
        case lessonSummary = "lesson_summary"
        case upcomingLessons = "upcoming_lessons"
        case planChange = "plan_change"
    }
}

extension PlacementResult {
    public static let jsonSchema: JSONValue = [
        "type": "object",
        "properties": [
            "level": ["type": "string", "enum": ["below_A2", "A2", "B1", "B2", "C1"]],
            "summary": ["type": "string"],
            "skills": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "skill": ["type": "string"],
                        "strengths": ["type": "string"],
                        "weaknesses": ["type": "string"],
                    ],
                    "required": ["skill", "strengths", "weaknesses"],
                    "additionalProperties": false,
                ],
            ],
        ],
        "required": ["level", "summary", "skills"],
        "additionalProperties": false,
    ]
}

extension LessonOutline {
    static let jsonSchema: JSONValue = [
        "type": "object",
        "properties": [
            "topic": ["type": "string"],
            "goal": ["type": "string"],
            "theory_minutes": ["type": "integer"],
            "practice_minutes": ["type": "integer"],
            "conversation_minutes": ["type": "integer"],
        ],
        "required": ["topic", "goal", "theory_minutes", "practice_minutes", "conversation_minutes"],
        "additionalProperties": false,
    ]
}

extension CoursePlan {
    public static let jsonSchema: JSONValue = [
        "type": "object",
        "properties": [
            "goal": ["type": "string"],
            "modules": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "goal": ["type": "string"],
                        "weeks": ["type": "integer"],
                        "target_level": ["type": "string", "enum": ["A2", "B1", "B2", "C1", "C2"]],
                    ],
                    "required": ["title", "goal", "weeks", "target_level"],
                    "additionalProperties": false,
                ],
            ],
            "upcoming_lessons": ["type": "array", "items": LessonOutline.jsonSchema],
        ],
        "required": ["goal", "modules", "upcoming_lessons"],
        "additionalProperties": false,
    ]
}

extension StudentProfile {
    static let jsonSchema: JSONValue = [
        "type": "object",
        "properties": [
            "difficulties": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "item": ["type": "string"],
                        "status": ["type": "string", "enum": ["new", "practicing", "mastered"]],
                        "last_lesson": ["type": "integer"],
                        "context": ["type": "string"],
                        "example": ["type": "string"],
                    ],
                    "required": ["item", "status", "last_lesson", "context", "example"],
                    "additionalProperties": false,
                ],
            ],
            "mastered_topics": ["type": "array", "items": ["type": "string"]],
            "interests": ["type": "array", "items": ["type": "string"]],
        ],
        "required": ["difficulties", "mastered_topics", "interests"],
        "additionalProperties": false,
    ]
}

extension LessonReview {
    public static let jsonSchema: JSONValue = [
        "type": "object",
        "properties": [
            "report": FeedbackReport.lessonSchema,
            "lesson_summary": ["type": "string"],
            "profile": StudentProfile.jsonSchema,
            "upcoming_lessons": ["type": "array", "items": LessonOutline.jsonSchema],
            "plan_change": ["type": "string"],
        ],
        "required": ["report", "lesson_summary", "profile", "upcoming_lessons", "plan_change"],
        "additionalProperties": false,
    ]
}
