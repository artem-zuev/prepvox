struct MarkdownBlock: Equatable, Sendable {
    var html: String
    var lines: ClosedRange<Int>?
    var headingLevel: Int?
}
