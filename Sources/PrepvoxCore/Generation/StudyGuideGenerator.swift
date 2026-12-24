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
        var guide = ""
        var words = WordCount()
        var finished = false
        for try await event in client.stream(request) {
            switch event {
            case .textDelta(let delta):
                guide += delta
                if words.add(delta) { await progress(words.total) }
            case .stop(let reason):
                try reason.requireFinished()
                finished = true
            }
        }
        guard finished else { throw LLMError.incomplete }
        guard guide.contains(where: { !$0.isWhitespace }) else { throw LLMError.emptyResponse }
        return guide.trimmingCharacters(in: .newlines) + "\n"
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
