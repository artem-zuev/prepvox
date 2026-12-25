import Foundation
@testable import PrepvoxCore

func makePracticeQuestion(_ id: Int, _ text: String) -> PracticeQuestion {
    PracticeQuestion(id: id, question: text, rubric: PracticeRubric(keyPoints: ["KEY \(id)"], alternatives: ["ALT \(id)"], mistakes: ["MISTAKE \(id)"]), card: "### Card \(id)")
}

let practicePlan = PracticePlan(
    topics: [
        PracticeTopic(title: "Kafka", questions: [makePracticeQuestion(1, "What is a partition?"), makePracticeQuestion(2, "How is order kept?")]),
        PracticeTopic(title: "GC", questions: [makePracticeQuestion(3, "What does G1 do?")]),
    ],
    openingLine: "Hello. What is a partition?"
)

let practiceSetup = InterviewSetup(title: "T", vacancy: "VAC", resume: "RES", interviewLanguage: "en-US", nativeLanguage: "ru", durationMinutes: 30)

let studyGuideSource = PracticeSource.studyGuide(interviewId: UUID(uuidString: "6F8A8E0A-0000-4000-8000-000000000001")!, title: "Backend at Lumora", topics: ["Kafka", "GC"])

func makeLesson(_ marks: [TutorMark] = [], in phase: TimePhase = .normal) -> PracticeLesson {
    var lesson = PracticeLesson(plan: practicePlan)
    for (index, mark) in marks.enumerated() {
        lesson.apply(mark, in: phase, answer: "answer \(index + 1)", answerTurn: index * 2 + 1, replyTurn: index * 2 + 2)
    }
    return lesson
}

func makePracticeInterview(status: InterviewStatus = .finished, attempts: [PracticeAttempt] = []) -> Interview {
    var practice = Practice(source: studyGuideSource)
    practice.plan = practicePlan
    practice.attempts = attempts
    return Interview(id: UUID(), createdAt: Date(timeIntervalSince1970: 0), setup: practiceSetup, status: status, plan: nil,
                     turns: feedbackInterview.turns, report: nil, practice: practice)
}
