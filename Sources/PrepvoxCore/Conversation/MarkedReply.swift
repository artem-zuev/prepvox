extension TutorMark {
    var line: String { "[\(rawValue)]" }
}

struct MarkedReply: Sendable {
    private static let maxMarkLength = 40

    let allowed: Set<TutorMark>
    private(set) var mark: TutorMark?
    private var head = ""

    init(allowed: Set<TutorMark>) {
        self.allowed = allowed
    }

    mutating func spokenText(in delta: String) throws -> String {
        guard mark == nil else { return delta }
        head += delta
        let text = head.drop(while: \.isWhitespace)
        guard let first = text.first else { return "" }
        guard first == "[" else { throw LLMError.decoding(head) }
        guard let end = text.firstIndex(of: "]") else {
            if text.count > Self.maxMarkLength { throw LLMError.decoding(head) }
            return ""
        }
        guard let found = allowed.first(where: { $0.line == text[...end].lowercased() }) else { throw LLMError.decoding(head) }
        mark = found
        return String(text[end...].dropFirst().drop(while: \.isWhitespace))
    }
}
