import Testing
@testable import PrepvoxCore

@Suite struct StudyGuideQuestionTests {
    private func prompts(asking questions: [StudyGuideQuestion]) -> [String] {
        var shown: [StudyGuideQuestion] = []
        for question in questions { shown.insert(question, at: question.position(in: shown)) }
        return shown.map(\.prompt)
    }

    @Test func questionGoesAfterTheLastOneOfItsBlock() {
        let questions = [makeQuestion("a", block: 1), makeQuestion("b", block: 5), makeQuestion("c", block: 1)]
        #expect(prompts(asking: questions) == ["a", "c", "b"])
    }

    @Test func followUpGoesRightAfterItsExplanation() {
        let first = makeQuestion("first", block: 1)
        let questions = [first, makeQuestion("second", block: 1), makeQuestion("follow-up", about: first)]
        #expect(prompts(asking: questions) == ["first", "follow-up", "second"])
    }

    @Test func followUpToADeletedExplanationStaysInItsBlock() {
        let deleted = makeQuestion("deleted", block: 1)
        let questions = [makeQuestion("a", block: 1), makeQuestion("b", block: 2), makeQuestion("follow-up", about: deleted)]
        #expect(prompts(asking: questions) == ["a", "follow-up", "b"])
    }

    @Test func excerptIsOneShortLine() {
        #expect(StudyGuideQuestion.excerpt(" acks=all\n\n\tand  retries ") == "acks=all and retries")
        #expect(StudyGuideQuestion.excerpt(String(repeating: "a", count: 160)).count == 160)
        #expect(StudyGuideQuestion.excerpt(String(repeating: "b", count: 161)) == String(repeating: "b", count: 160) + "…")
    }
}
