import Foundation
import Testing
@testable import PrepvoxCore

private func makeStorage() -> Storage {
    Storage(baseURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
            remove: { try FileManager.default.removeItem(at: $0) })
}

private func makeInterview(createdAt: TimeInterval = 1_700_000_000, status: InterviewStatus = .draft) -> Interview {
    Interview(
        id: UUID(),
        createdAt: Date(timeIntervalSince1970: createdAt),
        setup: InterviewSetup(title: "T", vacancy: "V", resume: "R", interviewLanguage: "en-US", nativeLanguage: "ru", durationMinutes: 30),
        status: status,
        plan: nil,
        turns: [Turn(id: 1, speaker: .interviewer, text: "Hi", translation: nil, startedAt: 0, endedAt: 1, interrupted: false, audioFile: nil, words: nil, timings: nil)],
        report: nil
    )
}

@Suite struct StorageTests {
    @Test func saveAndLoad() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        let loaded = try storage.load(id: interview.id)
        #expect(loaded.id == interview.id)
        #expect(loaded.setup == interview.setup)
        #expect(loaded.status == interview.status)
        #expect(loaded.turns == interview.turns)
    }

    @Test func saveCreatesAnswersDirectory() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        let url = storage.sessionAudioURL(interviewId: interview.id)
        #expect(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))
        #expect(url.path.hasSuffix("answers/session.m4a"))
    }

    @Test func listSortedNewestFirst() throws {
        let storage = makeStorage()
        let older = makeInterview(createdAt: 1_700_000_000)
        let newer = makeInterview(createdAt: 1_700_000_100)
        try storage.save(older)
        try storage.save(newer)
        #expect(try storage.list().map(\.id) == [newer.id, older.id])
    }

    @Test func listEmptyWhenNothingSaved() throws {
        #expect(try makeStorage().list().isEmpty)
    }

    @Test func listSkipsCorruptEntries() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let storage = Storage(baseURL: base)
        let valid = makeInterview()
        try storage.save(valid)
        let brokenDir = base.appendingPathComponent("interviews/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: brokenDir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: brokenDir.appendingPathComponent("interview.json"))
        #expect(try storage.list().map(\.id) == [valid.id])
    }

    @Test func settingsDefaultWhenMissing() {
        #expect(makeStorage().loadSettings() == AppSettings())
    }

    @Test func settingsRoundTrip() throws {
        let storage = makeStorage()
        var settings = AppSettings()
        settings.silenceToCommit = 2.0
        try storage.saveSettings(settings)
        #expect(storage.loadSettings() == settings)
    }

    @Test func marksInProgressAsInterrupted() throws {
        let storage = makeStorage()
        let running = makeInterview(status: .inProgress)
        let done = makeInterview(status: .finished)
        try storage.save(running)
        try storage.save(done)
        #expect(try storage.markInProgressAsInterrupted() == [running.id])
        #expect(try storage.load(id: running.id).status == .interrupted)
        #expect(try storage.load(id: done.id).status == .finished)
    }

    @Test func courseSaveLoadAndList() throws {
        let storage = makeStorage()
        var older = makeCourse(lessonsDone: 2)
        older.title = "Anna — English"
        var newer = makeCourse()
        newer.createdAt = older.createdAt.addingTimeInterval(100)
        try storage.save(older)
        try storage.save(newer)
        #expect(try storage.loadCourse(id: older.id) == older)
        #expect(try storage.listCourses().map(\.id) == [newer.id, older.id])
    }

    @Test func legacyInterviewJSONHasNoCourse() throws {
        let json = #"{"id":"\#(UUID().uuidString)","createdAt":0,"setup":{"title":"T","vacancy":"V","resume":"R","interviewLanguage":"en-US","nativeLanguage":"ru","durationMinutes":30},"status":"finished","turns":[]}"#
        let interview = try JSONDecoder().decode(Interview.self, from: Data(json.utf8))
        #expect(interview.course == nil)
        #expect(interview.practice == nil)
        #expect(interview.mode == .interview)
    }

    @Test func lessonSessionsAreNotInterviews() throws {
        let storage = makeStorage()
        let courseId = UUID()
        var placement = makeInterview()
        placement.course = CourseLink(courseId: courseId, lesson: 0)
        var lesson = makeInterview()
        lesson.course = CourseLink(courseId: courseId, lesson: 3)
        let interview = makeInterview()
        for session in [placement, lesson, interview] { try storage.save(session) }
        let loaded = try storage.list()
        #expect(Set(loaded.filter { $0.mode == .interview }.map(\.id)) == [interview.id])
        #expect(try storage.load(id: placement.id).mode == .placement)
        #expect(try storage.load(id: lesson.id).course == CourseLink(courseId: courseId, lesson: 3))
        #expect(try storage.load(id: lesson.id).mode == .lesson)
    }

    @Test func legacyCourseJSONHasNoTitle() throws {
        let json = #"{"id":"\#(UUID().uuidString)","createdAt":0,"setup":{"targetLanguage":"en-US","nativeLanguage":"ru","weeks":4,"lessonMinutes":30},"profile":{"difficulties":[],"mastered_topics":[],"interests":[]},"lessons":[]}"#
        let course = try JSONDecoder().decode(Course.self, from: Data(json.utf8))
        #expect(course.title == nil)
        #expect(course.setup.targetLanguage == "en-US")
    }

    @Test func deleteInterviewRemovesItsAudio() throws {
        let storage = makeStorage()
        let deleted = makeInterview()
        let kept = makeInterview()
        try storage.save(deleted)
        try storage.save(kept)
        let audio = storage.sessionAudioURL(interviewId: deleted.id)
        try Data("audio".utf8).write(to: audio)
        try storage.delete(id: deleted.id)
        try storage.delete(id: deleted.id)
        #expect(try storage.list().map(\.id) == [kept.id])
        #expect(!FileManager.default.fileExists(atPath: audio.path))
    }

    @Test func studyGuideSaveLoadAndReplace() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        #expect(storage.loadStudyGuide(interviewId: interview.id) == nil)
        try storage.saveStudyGuide("# Guide\n\nКафка\n", interviewId: interview.id)
        #expect(storage.loadStudyGuide(interviewId: interview.id) == "# Guide\n\nКафка\n")
        #expect(storage.studyGuideURL(interviewId: interview.id).path.hasSuffix("\(interview.id.uuidString)/study-guide.md"))
        try storage.saveStudyGuide("# New", interviewId: interview.id)
        #expect(storage.loadStudyGuide(interviewId: interview.id) == "# New")
        #expect(try storage.load(id: interview.id).setup == interview.setup)
    }

    @Test func studyGuideGoesWithItsInterview() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        try storage.saveStudyGuide("# Guide", interviewId: interview.id)
        try storage.delete(id: interview.id)
        #expect(storage.loadStudyGuide(interviewId: interview.id) == nil)
        #expect(!FileManager.default.fileExists(atPath: storage.studyGuideURL(interviewId: interview.id).path))
    }

    @Test func studyGuideDoesNotRecreateADeletedInterview() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        try storage.delete(id: interview.id)
        #expect(throws: (any Error).self) { try storage.saveStudyGuide("# Guide", interviewId: interview.id) }
        let folder = storage.studyGuideURL(interviewId: interview.id).deletingLastPathComponent()
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(try storage.list().isEmpty)
    }

    @Test func explanationsKeepTheirOrder() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        #expect(try storage.loadExplanations(interviewId: interview.id).isEmpty)
        let explanations = [makeExplanation("second"), makeExplanation("first"), makeExplanation("third")]
        try storage.saveExplanations(explanations, interviewId: interview.id)
        #expect(try storage.loadExplanations(interviewId: interview.id) == explanations)
        try storage.saveExplanations([explanations[0], explanations[2]], interviewId: interview.id)
        #expect(try storage.loadExplanations(interviewId: interview.id) == [explanations[0], explanations[2]])
    }

    @Test func unreadableExplanationsAreAnError() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        let folder = storage.studyGuideURL(interviewId: interview.id).deletingLastPathComponent()
        try Data("not json".utf8).write(to: folder.appendingPathComponent("study-guide-explanations.json"))
        #expect(throws: (any Error).self) { try storage.loadExplanations(interviewId: interview.id) }
    }

    @Test func explanationsDoNotRecreateADeletedInterview() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        try storage.delete(id: interview.id)
        #expect(throws: (any Error).self) { try storage.saveExplanations([makeExplanation("late")], interviewId: interview.id) }
        #expect(try storage.list().isEmpty)
    }

    @Test func newStudyGuideRemovesOldExplanations() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        try storage.saveStudyGuide("# Guide", interviewId: interview.id)
        try storage.saveExplanations([makeExplanation("old")], interviewId: interview.id)
        try storage.saveStudyGuide("# New", interviewId: interview.id)
        #expect(try storage.loadExplanations(interviewId: interview.id).isEmpty)
    }

    @Test func failedStudyGuideReplacementKeepsExplanations() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        try storage.saveExplanations([makeExplanation("old")], interviewId: interview.id)
        let blocker = storage.studyGuideURL(interviewId: interview.id).appendingPathComponent("blocker")
        try FileManager.default.createDirectory(at: blocker, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try storage.saveStudyGuide("# New", interviewId: interview.id) }
        #expect(try storage.loadExplanations(interviewId: interview.id).map(\.question.prompt) == ["old"])
    }

    @Test func deleteCourseRemovesOnlyItsSessions() throws {
        let storage = makeStorage()
        let deleted = makeCourse()
        let kept = makeCourse()
        var placement = makeInterview()
        placement.course = CourseLink(courseId: deleted.id, lesson: 0)
        var lesson = makeInterview(status: .finished)
        lesson.course = CourseLink(courseId: deleted.id, lesson: 1)
        var unfinished = makeInterview()
        unfinished.course = CourseLink(courseId: deleted.id, lesson: 2)
        var keptLesson = makeInterview()
        keptLesson.course = CourseLink(courseId: kept.id, lesson: 1)
        let interview = makeInterview()
        try storage.save(deleted)
        try storage.save(kept)
        for session in [placement, lesson, unfinished, keptLesson, interview] { try storage.save(session) }
        let audio = storage.sessionAudioURL(interviewId: lesson.id)
        try Data("audio".utf8).write(to: audio)
        try storage.deleteCourse(id: deleted.id)
        try storage.deleteCourse(id: deleted.id)
        #expect(try storage.listCourses().map(\.id) == [kept.id])
        #expect(Set(try storage.list().map(\.id)) == [keptLesson.id, interview.id])
        #expect(!FileManager.default.fileExists(atPath: audio.path))
    }

    @Test(arguments: [studyGuideSource, .ownTopics(text: "Коллекции Java")]) func practiceSaveAndLoad(_ source: PracticeSource) throws {
        let storage = makeStorage()
        var lesson = makePracticeInterview(status: .interrupted, attempts: makeLesson([.question, .incorrect, .correct]).attempts)
        lesson.practice?.source = source
        try storage.save(lesson)
        let loaded = try storage.load(id: lesson.id)
        #expect(loaded.practice == lesson.practice)
        #expect(loaded.mode == .practice)
        #expect(loaded.practice?.attempts.result(of: 1) == .afterExplanation)
    }

    @Test func practiceDoesNotDependOnItsInterview() throws {
        let storage = makeStorage()
        let interview = makeInterview()
        try storage.save(interview)
        try storage.saveStudyGuide("## Kafka", interviewId: interview.id)
        let lesson = makePracticeInterview()
        try storage.savePracticeMaterial("## Kafka\n\nТекст", interviewId: lesson.id)
        try storage.save(lesson)
        try storage.saveStudyGuide("## GC", interviewId: interview.id)
        #expect(try storage.loadPracticeMaterial(interviewId: lesson.id) == "## Kafka\n\nТекст")
        try storage.delete(id: interview.id)
        #expect(try storage.loadPracticeMaterial(interviewId: lesson.id) == "## Kafka\n\nТекст")
        #expect(try storage.list().map(\.id) == [lesson.id])
        try storage.delete(id: lesson.id)
        #expect(throws: (any Error).self) { try storage.loadPracticeMaterial(interviewId: lesson.id) }
    }
}
