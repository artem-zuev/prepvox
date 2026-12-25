import Foundation

public struct StudyGuideGenerator: Sendable {
    private let client: any LLMClient

    public init(client: any LLMClient) {
        self.client = client
    }

    public func write(interview: Interview, report: FeedbackReport, settings: AppSettings,
                      progress: @Sendable (Int) async -> Void = { _ in }) async throws -> String {
        let request = MessageRequest(
            model: settings.backgroundModel.model,
            maxTokens: 64000,
            system: Prompts.studyGuideSystem,
            messages: [Message(role: .user, content: Prompts.studyGuideInstruction(interview: interview, report: report))],
            effort: settings.backgroundModel.effort.rawValue
        )
        var words = WordCount()
        return try await client.markdown(request) { delta in
            if words.add(delta) { await progress(words.total) }
        }
    }
}

private struct WordCount {
    private(set) var total = 0
    private var inToken = false
    private var tokenCounted = false

    mutating func add(_ text: String) -> Bool {
        let before = total
        for character in text {
            if character.isWhitespace {
                inToken = false
                continue
            }
            if !inToken {
                inToken = true
                tokenCounted = false
            }
            if !tokenCounted, character.isLetter || character.isNumber {
                total += 1
                tokenCounted = true
            }
        }
        return total != before
    }
}
