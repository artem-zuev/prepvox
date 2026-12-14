import Foundation

public struct CourseGenerator: Sendable {
    private let client: ClaudeClient
    private let model: String

    public init(client: ClaudeClient, model: String) {
        self.client = client
        self.model = model
    }

    public func placementPlan(course: Course) async throws -> InterviewPlan {
        try await generate(system: Prompts.teacherSystem(course: course),
                           instruction: Prompts.placementPlanInstruction(course: course),
                           schema: InterviewPlan.jsonSchema)
    }

    public func assessPlacement(course: Course, session: Interview) async throws -> PlacementResult {
        try await generate(system: Prompts.assessorSystem,
                           instruction: Prompts.placementAssessmentInstruction(course: course, session: session),
                           schema: PlacementResult.jsonSchema)
    }

    public func coursePlan(course: Course) async throws -> CoursePlan {
        try await generate(system: Prompts.teacherSystem(course: course),
                           instruction: Prompts.coursePlanInstruction(course: course),
                           schema: CoursePlan.jsonSchema)
    }

    public func lessonPlan(course: Course, lesson: Int) async throws -> InterviewPlan {
        var plan: InterviewPlan = try await generate(system: Prompts.teacherSystem(course: course),
                                                     instruction: Prompts.lessonPlanInstruction(course: course, lesson: lesson),
                                                     schema: InterviewPlan.lessonSchema)
        for index in plan.blocks.indices {
            let card = plan.blocks[index].kind == .theory ? CardHTML.sanitize(plan.blocks[index].card ?? "") : ""
            plan.blocks[index].card = card.isEmpty ? nil : card
        }
        return plan
    }

    public func reviewLesson(course: Course, session: Interview, lesson: Int) async throws -> LessonReview {
        let metrics = FluencyMetrics.compute(turns: session.turns)
        var review: LessonReview = try await generate(
            system: Prompts.teacherSystem(course: course),
            instruction: Prompts.lessonReviewInstruction(course: course, session: session, lesson: lesson, metrics: metrics),
            schema: LessonReview.jsonSchema, maxTokens: 32000)
        let studentTurns = Set(session.turns.filter { $0.speaker == .candidate }.map(\.id))
        review.report.items = review.report.items.filter { studentTurns.contains($0.turnId) }
        return review
    }

    private func generate<T: Decodable>(system: String, instruction: String, schema: JSONValue, maxTokens: Int = 16000) async throws -> T {
        let request = MessageRequest(
            model: model, maxTokens: maxTokens, system: system,
            messages: [Message(role: .user, content: instruction)],
            effort: "high", jsonSchema: schema
        )
        var text = ""
        for try await event in client.stream(request) {
            switch event {
            case .textDelta(let delta): text += delta
            case .stop(let reason): if reason == "refusal" { throw ClaudeError.refusal(nil) }
            }
        }
        guard let value = try? JSONDecoder().decode(T.self, from: Data(text.utf8)) else {
            throw ClaudeError.decoding(text)
        }
        return value
    }
}
