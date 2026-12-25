import Foundation
@testable import PrepvoxCore

let studyGuideReport = FeedbackReport(
    summary: "SUMMARY",
    strengths: ["STRENGTH"],
    items: [FeedbackItem(turnId: 2, quote: "I worked with Kafka", category: .technical, issue: "ISSUE", betterVersion: "BETTER", explanation: "WHY")],
    focusAreas: ["Kafka delivery guarantees", "Answer structure"],
    answers: [
        AnswerReview(turnId: 2, question: "Kafka experience", rating: .weak, analysis: "WEAK ANALYSIS", strongAnswer: "WEAK MODEL"),
        AnswerReview(turnId: 4, question: "Teamwork", rating: .strong, analysis: "STRONG ANALYSIS", strongAnswer: "STRONG MODEL"),
    ]
)

func makeQuestion(_ prompt: String, block: Int = 0, about explanation: StudyGuideQuestion? = nil, selection: String = "SELECTION") -> StudyGuideQuestion {
    StudyGuideQuestion(askedAt: Date(timeIntervalSince1970: 1_700_000_000), block: explanation?.block ?? block,
                       explanationId: explanation?.id, selection: selection, prompt: prompt)
}

func makeExplanation(_ prompt: String, block: Int = 0, selection: String = "SELECTION", answer: String = "ANSWER") -> StudyGuideExplanation {
    StudyGuideExplanation(question: makeQuestion(prompt, block: block, selection: selection), answer: answer)
}
