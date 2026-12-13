import Foundation
import Testing
@testable import PrepvoxCore

private func plan(_ minutes: [(String, Int)]) -> InterviewPlan {
    InterviewPlan(
        blocks: minutes.map { PlanBlock(title: $0.0, goal: "", minutes: $0.1, sampleQuestions: []) },
        openingLine: ""
    )
}

private let threeBlocks = plan([("Intro", 5), ("Experience", 10), ("Technical", 15)])

@Suite struct InterviewClockTests {
    @Test func normalShowsCurrentBlock() {
        let note = InterviewClock(plan: threeBlocks, durationMinutes: 30).note(elapsed: 7 * 60 + 30)
        #expect(note.phase == .normal)
        #expect(note.text == "Elapsed 07:30 of 30:00. Current plan block: Experience.")
    }

    @Test func wrapUpInLastThreeMinutes() {
        let note = InterviewClock(plan: threeBlocks, durationMinutes: 30).note(elapsed: 27 * 60 + 1)
        #expect(note.phase == .wrapUp)
        #expect(note.text.hasSuffix(" Move to your closing question."))
    }

    @Test func timeUpAfterDuration() {
        let note = InterviewClock(plan: threeBlocks, durationMinutes: 30).note(elapsed: 30 * 60)
        #expect(note.phase == .timeUp)
        #expect(note.text.hasSuffix(" Time is up: thank the candidate and close the interview in one or two sentences."))
    }

    @Test func beyondBlocksUsesLastBlock() {
        let short = plan([("Intro", 5), ("Experience", 15)])
        let note = InterviewClock(plan: short, durationMinutes: 30).note(elapsed: 25 * 60)
        #expect(note.text.contains("Current plan block: Experience."))
    }

    @Test func noBlocks() {
        let note = InterviewClock(plan: plan([]), durationMinutes: 30).note(elapsed: 60)
        #expect(note.text == "Elapsed 01:00 of 30:00.")
    }

    @Test func formatsLongDurations() {
        let note = InterviewClock(plan: threeBlocks, durationMinutes: 90).note(elapsed: 75 * 60)
        #expect(note.text.contains("75:00 of 90:00"))
    }
}
