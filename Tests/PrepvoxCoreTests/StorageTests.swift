import Foundation
import Testing
@testable import PrepvoxCore

private func makeStorage() -> Storage {
    Storage(baseURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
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
    let url = storage.answerAudioURL(interviewId: interview.id, turnId: 3)
    #expect(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))
    #expect(url.path.hasSuffix("answers/3.m4a"))
    #expect(storage.sessionAudioURL(interviewId: interview.id).path.hasSuffix("answers/session.m4a"))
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
