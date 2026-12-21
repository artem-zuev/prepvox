import Foundation
import PrepvoxCore

extension AppState {
    func create(_ setup: CourseSetup) throws -> Course {
        let course = Course(id: UUID(), createdAt: Date(), setup: setup)
        try save(course)
        return course
    }

    func save(_ course: Course) throws {
        try storage.save(course)
        if let index = courses.firstIndex(where: { $0.id == course.id }) {
            courses[index] = course
        } else {
            courses.insert(course, at: 0)
        }
    }

    @discardableResult
    func update(course id: UUID, _ change: (inout Course) -> Void) throws -> Course? {
        guard var course = courses.first(where: { $0.id == id }) else { return nil }
        change(&course)
        try save(course)
        return course
    }

    func isBusy(course id: UUID) -> Bool {
        interviews.contains { $0.course?.courseId == id && isBusy($0.id) }
    }

    func rename(course id: UUID, to title: String) throws {
        try update(course: id) { $0.title = title }
    }

    func delete(course id: UUID) throws {
        guard !isBusy(course: id) else { return }
        do {
            try storage.deleteCourse(id: id)
        } catch {
            reload()
            throw error
        }
        for session in interviews where session.course?.courseId == id { reportStatus[session.id] = nil }
        interviews.removeAll { $0.course?.courseId == id }
        courses.removeAll { $0.id == id }
        if selectedCourseID == id { selectedCourseID = nil }
    }

    func course(of session: Interview) -> Course? {
        courses.first { $0.id == session.course?.courseId }
    }

    func sessions(of course: Course) -> [Interview] {
        interviews.filter { $0.course?.courseId == course.id }
    }

    func createSession(course: Course, lesson: Int) throws -> Interview {
        let title = if lesson == 0 {
            String(localized: "Level check")
        } else if let topic = course.plan?.upcomingLessons.first?.topic {
            String(localized: "Lesson \(lesson) · \(topic)")
        } else {
            String(localized: "Lesson \(lesson)")
        }
        let setup = InterviewSetup(
            title: title, vacancy: "", resume: "",
            interviewLanguage: course.setup.targetLanguage, nativeLanguage: course.setup.nativeLanguage,
            durationMinutes: lesson == 0 ? CourseSetup.placementMinutes : course.setup.lessonMinutes
        )
        let session = Interview(id: UUID(), createdAt: Date(), setup: setup, status: .draft, plan: nil, turns: [], report: nil,
                                course: CourseLink(courseId: course.id, lesson: lesson))
        try save(session)
        return session
    }

    func makePlan(for session: Interview, client: any LLMClient) async throws -> InterviewPlan {
        guard let link = session.course else {
            return try await PlanGenerator(client: client).makePlan(setup: session.setup, settings: settings)
        }
        guard let course = course(of: session) else { throw CocoaError(.fileReadNoSuchFile) }
        let generator = CourseGenerator(client: client, model: settings.backgroundModel)
        return link.lesson == 0
            ? try await generator.placementPlan(course: course)
            : try await generator.lessonPlan(course: course, lesson: link.lesson)
    }

    func systemPrompt(for session: Interview, plan: InterviewPlan) -> String {
        guard let link = session.course, let course = course(of: session) else {
            return Prompts.interviewSystem(basePrompt: settings.interviewerPrompt, setup: session.setup, plan: plan)
        }
        return link.lesson == 0
            ? Prompts.placementSystem(course: course, plan: plan)
            : Prompts.lessonSystem(course: course, lesson: link.lesson, plan: plan)
    }

    func resultsReady(for session: Interview) -> Bool {
        guard session.mode == .placement else { return session.report != nil }
        guard let stage = course(of: session)?.stage else { return false }
        return stage != .placement && stage != .planning
    }

    func assessPlacement(_ session: Interview, generator: CourseGenerator) async throws {
        guard var course = course(of: session) else { return }
        if course.placement == nil {
            let placement = try await generator.assessPlacement(course: course, session: session)
            guard let updated = try update(course: course.id, { $0.placement = placement }) else { return }
            course = updated
        }
        if course.stage == .planning {
            let plan = try await generator.coursePlan(course: course)
            try update(course: course.id) { $0.plan = plan }
        }
    }

    func reviewLesson(_ session: Interview, generator: CourseGenerator) async throws {
        guard let lesson = session.course?.lesson, let course = course(of: session) else { return }
        let review = try await generator.reviewLesson(course: course, session: session, lesson: lesson)
        try update(course: course.id) { $0 = $0.applying(review, lesson: lesson, sessionId: session.id) }
        try update(interview: session.id) { $0.report = review.report }
    }
}

extension Interview {
    var hasAnswers: Bool {
        turns.contains { $0.speaker == .candidate && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

extension SessionMode {
    func choose<T>(interview: T, placement: T, lesson: T) -> T {
        switch self {
        case .interview: interview
        case .placement: placement
        case .lesson: lesson
        }
    }
}

extension CEFRLevel {
    var title: String {
        self == .belowA2 ? String(localized: "Below A2") : rawValue
    }
}
