import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct PracticeLessonTests {
    @Test func startsWithTheFirstQuestion() {
        let lesson = makeLesson()
        #expect(lesson.current == 1)
        #expect(lesson.stage == .firstAnswer)
        #expect(lesson.attempts.isEmpty)
        #expect(lesson.allowedMarks(in: .normal) == Set(TutorMark.allCases))
    }

    @Test func correctAnswerOpensTheNextQuestion() {
        #expect(makeLesson().action(for: .correct, in: .normal) == .ask(questionId: 2))
        let lesson = makeLesson([.correct])
        #expect(lesson.current == 2)
        #expect(lesson.stage == .firstAnswer)
        #expect(lesson.attempts.result(of: 1) == .unaided)
        #expect(lesson.attempts.first?.cardShown == false)
        #expect(makeLesson([.correct, .correct]).current == 3)
    }

    @Test(arguments: [TutorMark.partial, .incorrect]) func weakAnswerIsExplainedAndChecked(_ mark: TutorMark) {
        #expect(makeLesson().action(for: mark, in: .normal) == .explain)
        let lesson = makeLesson([mark])
        #expect(lesson.current == 1)
        #expect(lesson.stage == .check)
        #expect(lesson.attempts.first?.cardShown == true)
        #expect(lesson.attempts.result(of: 1) == .review)
    }

    @Test(arguments: [(TutorMark.correct, PracticeResult.afterExplanation), (.partial, .review), (.incorrect, .review)])
    func checkMovesOnWhateverTheAnswer(_ mark: TutorMark, _ result: PracticeResult) {
        #expect(makeLesson([.incorrect]).action(for: mark, in: .normal) == .ask(questionId: 2))
        let lesson = makeLesson([.incorrect, mark])
        #expect(lesson.current == 2)
        #expect(lesson.stage == .firstAnswer)
        #expect(lesson.attempts.result(of: 1) == result)
        #expect(lesson.attempts.map(\.stage) == [.firstAnswer, .check])
        #expect(lesson.attempts.map(\.cardShown) == [true, false])
    }

    @Test func clarifiesOncePerAnswer() {
        #expect(makeLesson().action(for: .unclear, in: .normal) == .clarify)
        var lesson = makeLesson([.unclear])
        #expect(lesson.current == 1)
        #expect(lesson.attempts.result(of: 1) == nil)
        #expect(lesson.allowedMarks(in: .normal) == [.correct, .partial, .incorrect, .question])
        let before = lesson
        lesson.apply(.unclear, in: .normal, answer: "again", answerTurn: 3, replyTurn: 4)
        #expect(lesson == before)
        #expect(makeLesson([.unclear, .correct]).allowedMarks(in: .normal).contains(.unclear))
    }

    @Test func candidatesQuestionKeepsTheState() {
        #expect(makeLesson().action(for: .question, in: .normal) == .answer)
        let asked = makeLesson([.question, .question])
        #expect(asked.current == 1)
        #expect(asked.stage == .firstAnswer)
        #expect(asked.attempts.result(of: 1) == nil)
        let check = makeLesson([.incorrect, .question])
        #expect(check.stage == .check)
        #expect(check.attempts.result(of: 1) == .review)
    }

    @Test func lastQuestionClosesTheLesson() {
        #expect(makeLesson([.correct, .correct]).action(for: .correct, in: .normal) == .close)
        #expect(makeLesson([.correct, .correct]).action(for: .incorrect, in: .normal) == .explain)
        #expect(makeLesson([.correct, .correct, .incorrect]).action(for: .incorrect, in: .normal) == .close)
        #expect(makeLesson([.correct, .correct, .correct]).current == nil)
    }

    @Test func littleTimeOpensNoNewQuestions() {
        #expect(makeLesson().action(for: .correct, in: .wrapUp) == .close)
        #expect(makeLesson().action(for: .incorrect, in: .wrapUp) == .explain)
        #expect(makeLesson().action(for: .unclear, in: .wrapUp) == .clarify)
        #expect(makeLesson([.incorrect]).action(for: .partial, in: .wrapUp) == .close)
        #expect(makeLesson([.correct], in: .wrapUp).current == nil)
    }

    @Test(arguments: TutorMark.allCases) func timeUpClosesOnAnyMark(_ mark: TutorMark) {
        #expect(makeLesson().action(for: mark, in: .timeUp) == .close)
        #expect(makeLesson([.unclear]).action(for: mark, in: .timeUp) == .close)
        let lesson = makeLesson([mark], in: .timeUp)
        #expect(lesson.current == nil)
        #expect(lesson.attempts.first?.cardShown == (mark == .partial || mark == .incorrect))
    }

    @Test func closedLessonOnlyRespondsAndCloses() {
        var lesson = makeLesson([.correct], in: .timeUp)
        #expect(lesson.allowedMarks(in: .timeUp) == [.question])
        #expect(lesson.action(for: .question, in: .normal) == .close)
        lesson.apply(.question, in: .timeUp, answer: "thanks", answerTurn: 3, replyTurn: 4)
        #expect(lesson.attempts.count == 1)
    }

    @Test func replyIsHeardOnlyForItsOwnTurn() {
        var lesson = makeLesson([.incorrect])
        lesson.markReplyHeard(turn: 9)
        #expect(lesson.attempts.first?.replyHeard == false)
        lesson.markReplyHeard(turn: 2)
        #expect(lesson.attempts.first?.replyHeard == true)
    }

    @Test func journalRecordsTheGradedAnswer() {
        #expect(makeLesson([.incorrect]).attempts == [
            PracticeAttempt(questionId: 1, stage: .firstAnswer, answerTurn: 1, replyTurn: 2, answer: "answer 1", mark: .incorrect, cardShown: true, replyHeard: false),
        ])
    }

    @Test func practiceSessionsAreASeparateMode() {
        #expect(makePracticeInterview().mode == .practice)
        #expect(makePracticeInterview(status: .interrupted).isReviewable)
        #expect(makePracticeInterview().sessionPlan == .practice(practicePlan))
        #expect(feedbackInterview.sessionPlan == nil)
    }

    @Test func settingAPlanKeepsTheRestOfThePractice() {
        var interview = makePracticeInterview(attempts: makeLesson([.correct]).attempts)
        interview.practice?.plan = nil
        #expect(interview.sessionPlan == nil)
        interview.sessionPlan = .practice(practicePlan)
        #expect(interview.practice?.plan == practicePlan)
        #expect(interview.practice?.attempts.count == 1)
        #expect(interview.plan == nil)
    }

    @Test func gradeOfAnAnswerIgnoresQuestionsAndOtherTurns() {
        let attempts = makeLesson([.question, .partial, .correct]).attempts
        #expect(attempts.grade(ofAnswer: 1) == nil)
        #expect(attempts.grade(ofAnswer: 3) == .partial)
        #expect(attempts.grade(ofAnswer: 5) == .correct)
        #expect(attempts.grade(ofAnswer: 7) == nil)
    }
}
