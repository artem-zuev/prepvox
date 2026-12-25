import Foundation

public enum MarkdownHTML {
    public static func render(_ markdown: String) -> String {
        blocks(markdown).map(\.html).joined()
    }

    static func blocks(_ markdown: String) -> [MarkdownBlock] {
        let source = markdown.components(separatedBy: "\n")
        var options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .full)
        options.appliesSourcePositionAttributes = true
        guard let text = try? AttributedString(markdown: markdown, options: options) else {
            return [MarkdownBlock(html: "<p>\(CardHTML.escape(markdown))</p>", lines: 1...source.count, headingLevel: nil)]
        }
        var blocks: [MarkdownBlock] = []
        var renderers: [Renderer] = []
        var topLevel: PresentationIntent.IntentType?
        for (intent, inline, range) in text.runs[\.presentationIntent, \.inlinePresentationIntent] {
            let components = Array(intent?.components.reversed() ?? [])
            if blocks.isEmpty || components.first == nil || components.first?.identity != topLevel?.identity {
                topLevel = components.first
                renderers.append(Renderer())
                blocks.append(MarkdownBlock(html: "", lines: nil, headingLevel: headingLevel(topLevel?.kind)))
            }
            let last = blocks.count - 1
            renderers[last].append(String(text[range].characters), blocks: components, inline: inline ?? [])
            for case (let position?, _) in text[range].runs[\.markdownSourcePosition] {
                let start = min(position.startLine, blocks[last].lines?.lowerBound ?? position.startLine)
                blocks[last].lines = start...max(start, position.endLine, blocks[last].lines?.upperBound ?? start)
            }
        }
        for index in blocks.indices { blocks[index].html = renderers[index].finish() }
        extendToBlankLine(&blocks, source: source)
        return blocks
    }

    private static func headingLevel(_ kind: PresentationIntent.Kind?) -> Int? {
        if case .header(let level)? = kind { level } else { nil }
    }

    private static func extendToBlankLine(_ blocks: inout [MarkdownBlock], source: [String]) {
        var limit = source.count
        for index in blocks.indices.reversed() {
            guard let lines = blocks[index].lines else { continue }
            var end = lines.upperBound
            while end < limit, source[end].contains(where: { !$0.isWhitespace }) { end += 1 }
            blocks[index].lines = lines.lowerBound...end
            limit = lines.lowerBound - 1
        }
    }

    private struct OpenBlock {
        let intent: PresentationIntent.IntentType
        var cellsWritten = 0
    }

    private struct Renderer {
        private var html = ""
        private var open: [OpenBlock] = []

        mutating func append(_ text: String, blocks: [PresentationIntent.IntentType], inline: InlinePresentationIntent) {
            var shared = 0
            while shared < open.count, shared < blocks.count, open[shared].intent.identity == blocks[shared].identity {
                shared += 1
            }
            while open.count > shared { closeBlock() }
            for index in blocks.indices.dropFirst(shared) {
                openBlock(blocks[index], next: blocks.indices.contains(index + 1) ? blocks[index + 1] : nil)
            }
            if blocks.isEmpty {
                html += "<p>\(CardHTML.escape(text.trimmingCharacters(in: .newlines)))</p>"
            } else if open.last?.intent.kind != .thematicBreak {
                html += Self.inlineHTML(text, inline)
            }
        }

        mutating func finish() -> String {
            while !open.isEmpty { closeBlock() }
            return html
        }

        private mutating func openBlock(_ intent: PresentationIntent.IntentType, next: PresentationIntent.IntentType?) {
            if case .tableCell(let column) = intent.kind, let row = open.indices.last {
                html += String(repeating: Self.emptyCell(header: isHeaderCell), count: max(0, column - open[row].cellsWritten))
                open[row].cellsWritten = column + 1
            }
            html += openingTag(intent.kind, next: next?.kind)
            open.append(OpenBlock(intent: intent))
        }

        private mutating func closeBlock() {
            let block = open.removeLast()
            if case .table(let columns)? = open.last?.intent.kind {
                html += String(repeating: Self.emptyCell(header: block.intent.kind == .tableHeaderRow),
                               count: max(0, columns.count - block.cellsWritten))
            }
            html += closingTag(block.intent.kind)
        }

        private func openingTag(_ kind: PresentationIntent.Kind, next: PresentationIntent.Kind?) -> String {
            switch kind {
            case .paragraph: "<p>"
            case .header(let level): "<h\(Self.headingLevel(level))>"
            case .orderedList:
                if case .listItem(let ordinal)? = next, ordinal != 1 { "<ol start=\"\(ordinal)\">" } else { "<ol>" }
            case .unorderedList: "<ul>"
            case .listItem: "<li>"
            case .codeBlock: "<pre><code>"
            case .thematicBreak: "<hr>"
            case .blockQuote: "<blockquote>"
            case .table: "<table>"
            case .tableHeaderRow: "<thead><tr>"
            case .tableRow: "<tr>"
            case .tableCell: isHeaderCell ? "<th>" : "<td>"
            @unknown default: ""
            }
        }

        private func closingTag(_ kind: PresentationIntent.Kind) -> String {
            switch kind {
            case .paragraph: "</p>"
            case .header(let level): "</h\(Self.headingLevel(level))>"
            case .orderedList: "</ol>"
            case .unorderedList: "</ul>"
            case .listItem: "</li>"
            case .codeBlock: "</code></pre>"
            case .blockQuote: "</blockquote>"
            case .table: "</table>"
            case .tableHeaderRow: "</tr></thead>"
            case .tableRow: "</tr>"
            case .tableCell: isHeaderCell ? "</th>" : "</td>"
            default: ""
            }
        }

        private static func headingLevel(_ level: Int) -> Int {
            min(max(level, 1), 6)
        }

        private var isHeaderCell: Bool {
            open.last?.intent.kind == .tableHeaderRow
        }

        private static func emptyCell(header: Bool) -> String {
            header ? "<th></th>" : "<td></td>"
        }

        private static func inlineHTML(_ text: String, _ intent: InlinePresentationIntent) -> String {
            if intent.contains(.lineBreak) { return "<br>" }
            var html = CardHTML.escape(text)
            if intent.contains(.code) { html = "<code>\(html)</code>" }
            if intent.contains(.strikethrough) { html = "<del>\(html)</del>" }
            if intent.contains(.emphasized) { html = "<em>\(html)</em>" }
            if intent.contains(.stronglyEmphasized) { html = "<strong>\(html)</strong>" }
            return html
        }
    }
}
