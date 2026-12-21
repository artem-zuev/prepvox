import Testing
@testable import PrepvoxCore

@Suite struct ConversationHistoryTests {
    private let note = TimeNote(phase: .normal, text: "Elapsed 1:00 of 30:00.")

    @Test func startsWithOpening() {
        let history = ConversationHistory(openingLine: "Hello!")
        #expect(history.messages == [
            Message(role: .user, content: "[Interview starts]"),
            Message(role: .assistant, content: "Hello!"),
        ])
    }

    @Test func candidateAddsUserWithTimeNote() {
        var history = ConversationHistory(openingLine: "Hello!")
        history.appendCandidate("  My answer \n", note: note)
        #expect(history.messages.last == Message(role: .user, content: "My answer\n\n<time>Elapsed 1:00 of 30:00.</time>"))
    }

    @Test func blankCandidateIsMarkedSilent() {
        var history = ConversationHistory(openingLine: "Hello!")
        history.appendCandidate("  \n", note: note)
        #expect(history.messages.last?.content == "[The candidate said nothing]\n\n<time>Elapsed 1:00 of 30:00.</time>")
    }

    @Test func previewDoesNotMutate() {
        let history = ConversationHistory(openingLine: "Hello!")
        var committed = history
        committed.appendCandidate("Answer", note: note)
        #expect(history.messages(withCandidate: "Answer", note: note) == committed.messages)
        #expect(history.messages.count == 2)
    }

    @Test func interruptedSuffix() {
        var history = ConversationHistory(openingLine: "Hello!")
        history.appendCandidate("Answer", note: note)
        history.appendInterviewer(" Next question ", interrupted: true)
        #expect(history.messages.last == Message(role: .assistant, content: "Next question [interrupted by the candidate]"))
    }

    @Test func consecutiveSameRoleMerges() {
        var history = ConversationHistory(openingLine: "Hello!")
        history.appendCandidate("One", note: note)
        history.appendCandidate("Two", note: note)
        #expect(history.messages.count == 3)
        #expect(history.messages.last?.content == "One\n\n<time>Elapsed 1:00 of 30:00.</time>\n\nTwo\n\n<time>Elapsed 1:00 of 30:00.</time>")
    }

    @Test func blankInterviewerReplyIgnored() {
        var history = ConversationHistory(openingLine: "Hello!")
        history.appendCandidate("Answer", note: note)
        history.appendInterviewer("  ", interrupted: false)
        #expect(history.messages.count == 3)
        #expect(history.messages.last?.role == .user)
    }

    @Test func lessonStartAndSilence() {
        var history = ConversationHistory(openingLine: "Hallo!", mode: .lesson)
        history.appendCandidate(" ", note: note)
        #expect(history.messages.first?.content == "[Lesson starts]")
        #expect(history.messages.last?.content == "[The student said nothing]\n\n<time>Elapsed 1:00 of 30:00.</time>")
    }

    @Test func lessonInterruptionNamesTheStudent() {
        var history = ConversationHistory(openingLine: "Hallo!", mode: .lesson)
        history.appendCandidate("Hi", note: note)
        history.appendInterviewer("Also", interrupted: true)
        #expect(history.messages.last?.content == "Also [interrupted by the student]")
        #expect(Prompts.lessonSystem(course: makeCourse(), lesson: 1, plan: InterviewPlan(blocks: [], openingLine: "")).contains("[interrupted by the student]"))
    }

    @Test func placementStart() {
        #expect(ConversationHistory(openingLine: "Hallo!", mode: .placement).messages.first?.content == "[Level check starts]")
    }
}
