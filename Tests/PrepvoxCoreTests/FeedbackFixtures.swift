import Foundation
@testable import PrepvoxCore

private let feedbackSetup = InterviewSetup(title: "T", vacancy: "VAC", resume: "RES", interviewLanguage: "en-US", nativeLanguage: "ru", durationMinutes: 30)

private func makeTurn(_ id: Int, _ speaker: Speaker, _ text: String, at start: TimeInterval, interrupted: Bool = false, words: [TimedWord]? = nil) -> Turn {
    Turn(id: id, speaker: speaker, text: text, translation: nil, startedAt: start, endedAt: start + 5, interrupted: interrupted, audioFile: nil, words: words, timings: nil)
}

let feedbackInterview = Interview(
    id: UUID(),
    createdAt: Date(timeIntervalSince1970: 0),
    setup: feedbackSetup,
    status: .finished,
    plan: nil,
    turns: [
        makeTurn(1, .interviewer, "Tell me about yourself", at: 0, interrupted: true),
        makeTurn(2, .candidate, "Um, I worked with Kafka", at: 20, words: [
            TimedWord(text: "Um", start: 20, end: 21, confidence: 0.9),
            TimedWord(text: "Kafka", start: 21, end: 22, confidence: 0.2),
        ]),
        makeTurn(3, .interviewer, "", at: 30),
        makeTurn(4, .candidate, "Fine", at: 65),
    ],
    report: nil
)
