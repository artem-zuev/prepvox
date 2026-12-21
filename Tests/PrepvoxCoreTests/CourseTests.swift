import Foundation
import Testing
@testable import PrepvoxCore

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

private func schemaText(_ schema: JSONValue) throws -> String {
    String(decoding: try JSONEncoder().encode(schema), as: UTF8.self)
}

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

@Suite struct LessonPlanTests {
    @Test func lessonSchemaAddsKindAndCard() throws {
        let data = try JSONEncoder().encode(InterviewPlan.lessonSchema)
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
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

@Suite struct CardHTMLTests {
    @Test func removesScriptsHandlersAndExternalResources() {
        let html = #"<h3>Perfekt</h3><div class="rule" onclick="steal()">haben + <b>Partizip</b></div><script>alert(1)</script><img src="https://evil.example/x.png"><a href="https://evil.example">Link</a><iframe src="https://evil.example"></iframe>"#
        let clean = CardHTML.sanitize(html).replacingOccurrences(of: "\n", with: "")
        #expect(!clean.contains("script"))
        #expect(!clean.contains("alert"))
        #expect(!clean.contains("onclick"))
        #expect(!clean.contains("evil.example"))
        #expect(!clean.contains("<img"))
        #expect(!clean.contains("<a"))
        #expect(!clean.contains("iframe"))
        #expect(clean.contains(#"<div class="rule">haben + <b>Partizip</b></div>"#))
        #expect(clean.contains("Link"))
        #expect(clean.hasPrefix("<h3>Perfekt"))
    }

    @Test func keepsOnlyKnownClassesAndEscapesText() {
        let clean = CardHTML.sanitize(#"<div class="fix evil"><span class="wrong" style="color:red">ich habe gegangen</span> → <span class="right">ich bin gegangen</span></div><p>1 &lt; 2</p>"#).replacingOccurrences(of: "\n", with: "")
        #expect(clean.contains(#"<div class="fix"><span class="wrong">ich habe gegangen</span>"#))
        #expect(clean.contains(#"<span class="right">ich bin gegangen</span>"#))
        #expect(!clean.contains("style"))
        #expect(clean.contains("1 &lt; 2"))
    }

    @Test func styleBlocksAndEmptyInput() {
        #expect(CardHTML.sanitize("") == "")
        #expect(!CardHTML.sanitize("<style>body{background:url(https://x)}</style><p>a</p>").contains("background"))
    }
}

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
        let metrics = FluencyMetrics.compute(turns: [])
        #expect(Prompts.lessonReviewInstruction(course: course, session: session, lesson: 2, metrics: metrics).contains("return an empty list"))
        #expect(Prompts.lessonReviewInstruction(course: course, session: session, lesson: 1, metrics: metrics).contains("starting with lesson 2"))
    }
}

private func sse(_ text: String) throws -> String {
    func event(_ payload: [String: Any]) throws -> String {
        "data: " + String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self) + "\n\n"
    }
    return try event(["type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": text]])
        + event(["type": "message_delta", "delta": ["stop_reason": "end_turn"]])
}

extension NetworkTests {
    @Suite struct CourseGeneratorTests {
        private func generator(_ json: String) throws -> CourseGenerator {
            let body = try sse(json)
            let session = StubURLProtocol.session { request in
                (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
            return CourseGenerator(client: ClaudeClient(apiKey: "sk-test", session: session, sleep: { _ in }), model: ModelChoice(provider: .anthropic, model: "claude-opus-5-5", effort: .high))
        }

        @Test func lessonPlanSanitizesCardsAndDropsCardsOutsideTheory() async throws {
            let json = #"{"blocks":[{"title":"Rule","goal":"g","minutes":10,"sample_questions":[],"kind":"theory","card":"<p onclick=\"x()\">Regel</p><script>x()</script>"},{"title":"Drill","goal":"g","minutes":10,"sample_questions":[],"kind":"practice","card":"<p>stray</p>"},{"title":"Empty","goal":"g","minutes":5,"sample_questions":[],"kind":"theory","card":""}],"opening_line":"Hallo"}"#
            let plan = try await generator(json).lessonPlan(course: makeCourse(), lesson: 1)
            #expect(plan.blocks.map { $0.card?.replacingOccurrences(of: "\n", with: "") } == ["<p>Regel</p>", nil, nil])
            #expect(plan.blocks.first?.kind == .theory)
            let request = try #require(StubURLProtocol.requests.first)
            let data = try #require(request.httpBody)
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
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
            let data = try #require(request.httpBody)
            let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(body["max_tokens"] as? Int == 32000)
        }
    }
}
