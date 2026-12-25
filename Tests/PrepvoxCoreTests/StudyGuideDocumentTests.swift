import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct StudyGuideDocumentTests {
    private let guide = """
    # Guide

    | Topic | Turn |
    |---|---|
    | Kafka | #2 |

    ## Kafka

    ```java
    run();

    stop();
    ```

    ---

    ## GC
    Pauses

    """

    private func added(_ explanation: StudyGuideExplanation, answer: String) -> String {
        let date = explanation.question.askedAt.formatted(date: .abbreviated, time: .shortened)
        return "> **Explanation** · \(date)\n>\n> **Question:** \(explanation.question.prompt)\n>\n> **About:** “SELECTION”\n>\n\(answer)"
    }

    @Test func withoutExplanationsNothingChanges() {
        #expect(StudyGuideDocument(guide).markdown(with: []) == guide)
    }

    @Test func exportPutsExplanationsAfterTheirBlocks() {
        let table = makeExplanation("table", block: 1)
        let code = makeExplanation("code", block: 3, answer: "Look:\n\n```java\nrun();\n\nstop();\n```")
        let heading = makeExplanation("heading", block: 5)
        let last = makeExplanation("last", block: 6)
        let second = makeExplanation("second", block: 6)
        let expected = """
        # Guide

        | Topic | Turn |
        |---|---|
        | Kafka | #2 |

        \(added(table, answer: "> ANSWER"))

        ## Kafka

        ```java
        run();

        stop();
        ```

        \(added(code, answer: "> Look:\n>\n> ```java\n> run();\n>\n> stop();\n> ```"))

        ---

        ## GC

        \(added(heading, answer: "> ANSWER"))

        Pauses

        \(added(last, answer: "> ANSWER"))

        \(added(second, answer: "> ANSWER"))

        """
        #expect(StudyGuideDocument(guide).markdown(with: [table, last, second, heading, code]) == expected)
    }

    @Test func exportKeepsTheRestOfTheDocumentIntact() {
        let explanations = (0..<7).map { makeExplanation("q\($0)", block: $0, answer: "| a |\n|---|\n| 1 |") }
        let exported = MarkdownHTML.blocks(StudyGuideDocument(guide).markdown(with: explanations))
        let quotes = exported.filter { $0.html.hasPrefix("<blockquote>") }
        #expect(exported.filter { !$0.html.hasPrefix("<blockquote>") }.map(\.html) == StudyGuideDocument(guide).blockHTML)
        #expect(quotes.count == 7)
        #expect(quotes.allSatisfy { $0.html.contains("<table>") })
    }

    @Test func exportShowsPromptAndSelectionAsText() {
        let explanation = makeExplanation("<script>x</script>\n# **why** read_committed?", selection: "a [link](x) `code` &amp;")
        let html = MarkdownHTML.render(StudyGuideDocument("Text").markdown(with: [explanation]))
        #expect(html.contains("&lt;script&gt;x&lt;/script&gt; # **why** read_committed?"))
        #expect(html.contains("“a [link](x) `code` &amp;amp;”"))
    }

    @Test func sectionRunsFromItsTopicToTheNext() {
        let document = StudyGuideDocument(guide)
        #expect(document.section(around: 1) == 0..<2)
        #expect(document.section(around: 2) == 2..<5)
        #expect(document.section(around: 4) == 2..<5)
        #expect(document.section(around: 6) == 5..<7)
        #expect(document.source(2..<5) == "## Kafka\n\n```java\nrun();\n\nstop();\n```")
        #expect(document.source(5..<7) == "## GC\nPauses")
        #expect(document.topics(outside: 2..<5) == ["# Guide", "## GC"])
    }

    @Test func textBeforeTheFirstTopicIsASection() {
        let document = StudyGuideDocument("Intro\n\n## Kafka\n\nText")
        #expect(document.section(around: 0) == 0..<1)
        #expect(document.source(0..<1) == "Intro")
    }

    @Test func sectionsAreTheTopicsWithTheirText() {
        let document = StudyGuideDocument("# Guide\n\nIntro\n\n## Kafka `acks`\n\nText\n\n### How\n\nMore\n\n## GC\n\nPauses\n")
        #expect(document.sections.map(\.title) == ["Kafka acks", "GC"])
        #expect(document.sections.map(\.markdown) == ["## Kafka `acks`\n\nText\n\n### How\n\nMore", "## GC\n\nPauses"])
    }

    @Test func sectionsKeepExplanationsFromTheExport() {
        let exported = StudyGuideDocument(guide).markdown(with: [makeExplanation("why", block: 3, answer: "## BECAUSE")])
        let sections = StudyGuideDocument(exported).sections
        #expect(sections.map(\.title) == ["Kafka", "GC"])
        #expect(sections.first?.markdown.contains("> ## BECAUSE") == true)
    }
}
