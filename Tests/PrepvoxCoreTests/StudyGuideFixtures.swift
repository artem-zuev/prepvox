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
