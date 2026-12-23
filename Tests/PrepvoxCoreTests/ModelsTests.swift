import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct ModelsTests {
    @Test func planDecodesSnakeCase() throws {
        let json = #"{"blocks":[{"title":"Intro","goal":"g","minutes":5,"sample_questions":["Tell me about yourself"]}],"opening_line":"Hi!"}"#
        let plan = try JSONDecoder().decode(InterviewPlan.self, from: Data(json.utf8))
        #expect(plan.openingLine == "Hi!")
        #expect(plan.blocks[0].sampleQuestions.count == 1)
    }

    @Test func feedbackDecodesSnakeCase() throws {
        let json = #"{"summary":"s","strengths":["a"],"focus_areas":["f1","f2"],"items":[{"turn_id":3,"quote":"q","category":"possible_pronunciation","issue":"i","better_version":"b","explanation":"e"}]}"#
        let report = try JSONDecoder().decode(FeedbackReport.self, from: Data(json.utf8))
        #expect(report.items[0].category == .possiblePronunciation)
        #expect(report.items[0].betterVersion == "b")
        #expect(report.items[0].turnId == 3)
        #expect(report.focusAreas == ["f1", "f2"])
    }

    @Test func feedbackReadsAnswersAndOldReportsWithoutThem() throws {
        let old = #"{"summary":"s","strengths":[],"focus_areas":[],"items":[]}"#
        #expect(try decode(FeedbackReport.self, old).answers == nil)
        let current = #"{"summary":"s","strengths":[],"focus_areas":[],"items":[],"answers":[{"turn_id":4,"question":"q","rating":"incorrect","analysis":"a","strong_answer":"s"}]}"#
        let answers = try decode(FeedbackReport.self, current).answers
        #expect(answers == [AnswerReview(turnId: 4, question: "q", rating: .incorrect, analysis: "a", strongAnswer: "s")])
        let reencoded = try JSONEncoder().encode(FeedbackReport(summary: "s", strengths: [], items: [], focusAreas: []))
        #expect(!String(decoding: reencoded, as: UTF8.self).contains("answers"))
    }

    @Test func interviewRoundTrip() throws {
        let plan = InterviewPlan(
            blocks: [PlanBlock(title: "Intro", goal: "g", minutes: 5, sampleQuestions: ["q"])],
            openingLine: "Hi!"
        )
        let turns = [
            Turn(id: 1, speaker: .interviewer, text: "Hello", translation: "Hallo", startedAt: 0, endedAt: 2, interrupted: false, audioFile: nil, words: nil, timings: nil),
            Turn(
                id: 2, speaker: .candidate, text: "Hi", translation: nil, startedAt: 2, endedAt: 3, interrupted: true,
                audioFile: Storage.sessionAudioFile,
                words: [TimedWord(text: "Hi", start: 2.0, end: 2.5, confidence: 0.9)],
                timings: TurnTimings(lastVoiceAt: 2.5, finalTextAt: 2.75, firstTokenAt: 3.0, firstAudioAt: 3.25)
            ),
        ]
        let original = Interview(
            id: UUID(),
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            setup: InterviewSetup(title: "t", vacancy: "v", resume: "r", interviewLanguage: "en-US", nativeLanguage: "de", durationMinutes: 30),
            status: .inProgress,
            plan: plan,
            turns: turns,
            report: FeedbackReport(
                summary: "s",
                strengths: ["a"],
                items: [FeedbackItem(turnId: 2, quote: "q", category: .grammar, issue: "i", betterVersion: "b", explanation: "e")],
                focusAreas: ["f"]
            )
        )
        let decoded = try JSONDecoder().decode(Interview.self, from: JSONEncoder().encode(original))
        #expect(decoded.id == original.id)
        #expect(decoded.createdAt == original.createdAt)
        #expect(decoded.report == original.report)
        #expect(decoded.turns == original.turns)
        #expect(decoded.plan == original.plan)
        #expect(decoded.setup == original.setup)
        #expect(decoded.status == .inProgress)
    }

    @Test(arguments: [(["pl-PL", "uk-UA", "ru-RU"], "uk"), (["de-AT"], "de"), (["ja-JP"], "en"), ([], "en")])
    func nativeLanguageFollowsTheSystem(preferred: [String], expected: String) {
        #expect(AppSettings.nativeLanguage(preferred: preferred) == expected)
    }

    @Test func russianIsOfferedForInterviewsButNotForCourses() {
        #expect(AppSettings.interviewLanguages.contains("ru-RU"))
        #expect(!AppSettings.courseLanguages.contains { $0.hasPrefix("ru") })
        #expect(Set(AppSettings.courseLanguages).isSubset(of: AppSettings.interviewLanguages))
    }

    @Test(arguments: [("ru-RU", "ru", true), ("en-GB", "en", true), ("en-US", "ru", false)])
    func interviewInNativeLanguageComparesLanguageCodes(interview: String, native: String, expected: Bool) {
        let setup = InterviewSetup(title: "", vacancy: "", resume: "", interviewLanguage: interview, nativeLanguage: native, durationMinutes: 30)
        #expect(setup.isInNativeLanguage == expected)
    }

    @Test func settingsDefaults() {
        let settings = AppSettings()
        #expect(settings.silenceToCommit == 3.0)
        #expect(settings.liveModel == ModelChoice(provider: .anthropic, model: "claude-sonnet-5-5", effort: .low))
        #expect(settings.backgroundModel == ModelChoice(provider: .anthropic, model: "claude-opus-5-5", effort: .high))
        #expect(settings.transcriptMode == .both)
    }

    @Test func transcriptModeRoundTrips() throws {
        var settings = AppSettings()
        settings.transcriptMode = .translation
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.transcriptMode == .translation)
    }

    @Test func settingsDecodeMissingKeysAsDefaults() throws {
        let empty = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(empty == AppSettings())
        #expect(empty.inputDeviceUID == nil)
        #expect(empty.outputDeviceUID == nil)
        let partial = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"silenceToCommit":2.5}"#.utf8))
        var expected = AppSettings()
        expected.silenceToCommit = 2.5
        #expect(partial == expected)
    }

    @Test func appLanguageRoundTrips() throws {
        var settings = AppSettings()
        settings.appLanguage = .english
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.appLanguage == .english)
    }

    @Test func deviceSelectionRoundTrips() throws {
        var settings = AppSettings()
        settings.inputDeviceUID = "BuiltInMicrophoneDevice"
        settings.outputDeviceUID = "BuiltInSpeakerDevice"
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.inputDeviceUID == "BuiltInMicrophoneDevice")
        #expect(decoded.outputDeviceUID == "BuiltInSpeakerDevice")
    }

    @Test func appLanguageLocaleIdentifiers() {
        #expect(AppLanguage.system.localeIdentifier == nil)
        #expect(AppLanguage.english.localeIdentifier == "en")
    }

    @Test func settingsKeepVoicePersonaAndSkipUnknownOnes() throws {
        var settings = AppSettings()
        settings.elevenLabsVoicePersona = VoicePersona(gender: .female, age: .old)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.elevenLabsVoicePersona == VoicePersona(gender: .female, age: .old))
        let unknown = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"elevenLabsVoicePersona":{"gender":"robot","age":"young"},"durationMinutes":45}"#.utf8))
        #expect(unknown.elevenLabsVoicePersona == nil)
        #expect(unknown.durationMinutes == 45)
    }

    @Test func transcriptModeOffDecodes() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"transcriptMode":"off"}"#.utf8))
        #expect(settings.transcriptMode == .off)
    }

    @Test func sessionDisplayDefaultsToShowingLastReply() {
        #expect(SessionDisplay(transcriptMode: .both).showsLastReply)
    }

    @Test func courseDisplayIsOptionalAndRoundTrips() throws {
        var course = Course(id: UUID(), createdAt: Date(timeIntervalSince1970: 0),
                            setup: CourseSetup(targetLanguage: "en-US", nativeLanguage: "ru", weeks: 4, lessonMinutes: 30))
        let legacy = try JSONEncoder().encode(course)
        #expect(!String(decoding: legacy, as: UTF8.self).contains("display"))
        #expect(try JSONDecoder().decode(Course.self, from: legacy).display == nil)
        course.display = SessionDisplay(transcriptMode: .off, showsLastReply: false)
        #expect(try JSONDecoder().decode(Course.self, from: JSONEncoder().encode(course)).display == course.display)
    }

    @Test func interviewDisplayIsOptionalAndRoundTrips() throws {
        var interview = Interview(
            id: UUID(), createdAt: Date(timeIntervalSince1970: 0),
            setup: InterviewSetup(title: "t", vacancy: "v", resume: "r", interviewLanguage: "en-US", nativeLanguage: "ru", durationMinutes: 30),
            status: .draft, plan: nil, turns: [], report: nil
        )
        let legacy = try JSONEncoder().encode(interview)
        #expect(!String(decoding: legacy, as: UTF8.self).contains("display"))
        #expect(try JSONDecoder().decode(Interview.self, from: legacy).display == nil)
        interview.display = SessionDisplay(transcriptMode: .translation, showsLastReply: false)
        #expect(try JSONDecoder().decode(Interview.self, from: JSONEncoder().encode(interview)).display == interview.display)
    }

    @Test func unknownProviderKeepsOtherSettings() throws {
        let json = #"{"liveModel":{"provider":"gemini","model":"x","effort":"low"},"backgroundModel":{"provider":"ollama","model":"qwen3","effort":"medium"},"durationMinutes":45,"providers":{"ollamaContextLength":4096}}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(settings.liveModel == AppSettings().liveModel)
        #expect(settings.backgroundModel == ModelChoice(provider: .ollama, model: "qwen3", effort: .medium))
        #expect(settings.durationMinutes == 45)
        #expect(settings.providers.ollamaContextLength == 4096)
        #expect(settings.providers.ollamaBaseURL == "http://localhost:11434")
    }

    @Test func providerSettingsRoundTrip() throws {
        var settings = AppSettings()
        settings.liveModel = ModelChoice(provider: .claudeCLI, model: "sonnet", effort: .medium)
        settings.providers.openAIBaseURL = "https://openrouter.ai/api/v1"
        settings.providers.codexCLIPath = "/opt/codex"
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)) == settings)
    }

    @Test func interruptedCourseSessionsAreNotReviewed() {
        func session(lesson: Int?, _ status: InterviewStatus, answer: String = "Hi") -> Interview {
            Interview(
                id: UUID(), createdAt: Date(timeIntervalSince1970: 0),
                setup: InterviewSetup(title: "t", vacancy: "", resume: "", interviewLanguage: "en-US", nativeLanguage: "ru", durationMinutes: 30),
                status: status, plan: nil,
                turns: [Turn(id: 0, speaker: .candidate, text: answer, translation: nil, startedAt: 0, endedAt: 1, interrupted: false, audioFile: nil, words: nil, timings: nil)],
                report: nil, course: lesson.map { CourseLink(courseId: UUID(), lesson: $0) }
            )
        }
        #expect(session(lesson: nil, .interrupted).isReviewable)
        #expect(session(lesson: nil, .finished).isReviewable)
        #expect(session(lesson: 0, .finished).isReviewable)
        #expect(session(lesson: 3, .finished).isReviewable)
        #expect(!session(lesson: 0, .interrupted).isReviewable)
        #expect(!session(lesson: 3, .interrupted).isReviewable)
        #expect(!session(lesson: nil, .finished, answer: " \n").isReviewable)
    }
}
