import Foundation

public struct StudyGuideQuestion: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var askedAt: Date
    public let block: Int
    public let explanationId: UUID?
    public let selection: String
    public let prompt: String

    public init(id: UUID = UUID(), askedAt: Date = Date(), block: Int, explanationId: UUID?, selection: String, prompt: String) {
        self.id = id
        self.askedAt = askedAt
        self.block = block
        self.explanationId = explanationId
        self.selection = selection
        self.prompt = prompt
    }

    public static func excerpt(_ selection: String) -> String {
        let text = selection.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return text.count > 160 ? text.prefix(160).trimmingCharacters(in: .whitespaces) + "…" : text
    }

    public func position(in questions: [StudyGuideQuestion]) -> Int {
        let previous = questions.firstIndex { $0.id == explanationId } ?? questions.lastIndex { $0.block == block }
        return previous.map { $0 + 1 } ?? questions.count
    }
}
