import Foundation

public struct StudyGuideDocument: Sendable {
    let blocks: [MarkdownBlock]
    private let lines: [String]

    public init(_ markdown: String) {
        blocks = MarkdownHTML.blocks(markdown)
        lines = markdown.components(separatedBy: "\n")
    }

    public var blockHTML: [String] { blocks.map(\.html) }

    public struct Section: Equatable, Sendable {
        public let title: String
        public let markdown: String
    }

    public var sections: [Section] {
        blocks.indices.filter { blocks[$0].headingLevel == 2 }.map { heading in
            Section(title: Self.headingText(source(heading..<heading + 1)), markdown: source(section(around: heading)))
        }
    }

    private static func headingText(_ markdown: String) -> String {
        (try? AttributedString(markdown: markdown)).map { String($0.characters) } ?? markdown
    }

    func section(around block: Int) -> Range<Int> {
        let topics = blocks.indices.filter { isTopic($0) }
        return (topics.last { $0 <= block } ?? 0)..<(topics.first { $0 > block } ?? blocks.count)
    }

    func topics(outside section: Range<Int>) -> [String] {
        blocks.indices.filter { isTopic($0) && !section.contains($0) }.map { source($0..<$0 + 1) }
    }

    func source(_ range: Range<Int>) -> String {
        let known = blocks[range.clamped(to: blocks.indices)].compactMap(\.lines)
        guard let first = known.first, let last = known.last else { return "" }
        return lines.prefix(last.upperBound).dropFirst(first.lowerBound - 1).joined(separator: "\n")
    }

    public func markdown(with explanations: [StudyGuideExplanation]) -> String {
        var quotes: [Int: [String]] = [:]
        for explanation in explanations {
            quotes[lastLine(of: explanation.question.block), default: []].append(Self.quote(explanation))
        }
        return lines.indices.flatMap { index in
            guard let added = quotes[index + 1] else { return [lines[index]] }
            let next = lines.indices.contains(index + 1) ? lines[index + 1] : ""
            return [lines[index]] + added.flatMap { ["", $0] } + (next.isEmpty ? [] : [""])
        }
        .joined(separator: "\n")
    }

    private func isTopic(_ block: Int) -> Bool {
        blocks[block].headingLevel.map { $0 <= 2 } ?? false
    }

    private func lastLine(of block: Int) -> Int {
        blocks.prefix(block + 1).last { $0.lines != nil }?.lines?.upperBound ?? lines.count
    }

    private static func quote(_ explanation: StudyGuideExplanation) -> String {
        let question = explanation.question
        let text = """
        **Explanation** · \(question.askedAt.formatted(date: .abbreviated, time: .shortened))

        **Question:** \(plainText(question.prompt))

        **About:** “\(plainText(StudyGuideQuestion.excerpt(question.selection)))”

        \(explanation.answer)
        """
        return text.trimmingCharacters(in: .newlines).components(separatedBy: "\n")
            .map { $0.isEmpty ? ">" : "> \($0)" }
            .joined(separator: "\n")
    }

    private static func plainText(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacing(/[\\`*_\[\]<>&~]/) { "\\\($0.output)" }
    }
}
