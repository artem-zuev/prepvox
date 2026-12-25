import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct MarkdownHTMLTests {
    @Test func headingsAndParagraphs() {
        let html = MarkdownHTML.render("# Guide\n\nFirst line\nsecond line  \nafter break\n\n## Topic\n\n### Step\n\n---\n\nEnd")
        #expect(html == "<h1>Guide</h1><p>First line second line<br>after break</p><h2>Topic</h2><h3>Step</h3><hr><p>End</p>")
    }

    @Test func nestedLists() {
        let html = MarkdownHTML.render("- one\n  - inner\n- two\n\n3. three\n4. four")
        #expect(html == "<ul><li><p>one</p><ul><li><p>inner</p></li></ul></li><li><p>two</p></li></ul><ol start=\"3\"><li><p>three</p></li><li><p>four</p></li></ol>")
    }

    @Test func tableKeepsEmptyCellsInPlace() {
        let html = MarkdownHTML.render("| Topic | Note | Turn |\n|---|---|---|\n| Kafka |  | #12 |\n| JVM | GC |  |")
        #expect(html == "<table><thead><tr><th>Topic</th><th>Note</th><th>Turn</th></tr></thead>"
            + "<tr><td>Kafka</td><td></td><td>#12</td></tr><tr><td>JVM</td><td>GC</td><td></td></tr></table>")
    }

    @Test func codeBlockKeepsIndentationAndEscapes() {
        let html = MarkdownHTML.render("```java\nif (a < b) {\n    run();\n}\n```")
        #expect(html == "<pre><code>if (a &lt; b) {\n    run();\n}\n</code></pre>")
    }

    @Test func quoteAndInlineStyles() {
        let html = MarkdownHTML.render("> **Rule:** use *idempotent* `acks=all` ~~never~~")
        #expect(html == "<blockquote><p><strong>Rule:</strong> use <em>idempotent</em> <code>acks=all</code> <del>never</del></p></blockquote>")
    }

    @Test func cyrillicText() {
        #expect(MarkdownHTML.render("## Сборка мусора\n\nПауза «stop-the-world» & G1") == "<h2>Сборка мусора</h2><p>Пауза «stop-the-world» &amp; G1</p>")
    }

    @Test func htmlIsShownAsText() {
        let html = MarkdownHTML.render("<script>alert(1)</script>\n\nText <b onclick=\"x()\">bold</b>")
        #expect(!html.contains("<script"))
        #expect(!html.contains("<b "))
        #expect(html.contains("&lt;script&gt;alert(1)&lt;/script&gt;"))
        #expect(html.contains("&lt;b onclick=\"x()\"&gt;bold&lt;/b&gt;"))
    }

    @Test func linksAndImagesBecomePlainText() {
        let html = MarkdownHTML.render("Read [the docs](https://evil.example/a) and ![diagram](https://evil.example/i.png)")
        #expect(html == "<p>Read the docs and diagram</p>")
    }

    @Test func emptyInput() {
        #expect(MarkdownHTML.render("") == "")
    }

    @Test func blocksKnowTheirSourceLines() {
        let markdown = """
        # Guide

        First line
        second line

        - one
          - inner
        - two

          ```sql
          select 1;
          ```

        | a | b |
        |---|---|
        | 1 |  |

        ```java
        run();

        stop();
        ```

        ---

        End
        """
        let blocks = MarkdownHTML.blocks(markdown)
        #expect(blocks.map(\.lines) == [1...1, 3...4, 6...12, 14...16, 18...22, nil, 26...26])
        #expect(blocks.map(\.headingLevel) == [1, nil, nil, nil, nil, nil, nil])
        #expect(blocks.map(\.html).joined() == MarkdownHTML.render(markdown))
        #expect(blocks[1].html == "<p>First line second line</p>")
        #expect(blocks[5].html == "<hr>")
    }

    @Test(arguments: [
        ("Title\n---\n\nText", [1...2, 4...4]),
        ("- a\n-\n\nText", [1...2, 4...4]),
        ("| a |\n|---|\n\nText", [1...2, 4...4]),
        ("<div>\nx\n</div>\n\nText", [1...3, 5...5]),
        ("## Title\nText\n- item", [1...1, 2...2, 3...3]),
        ("```\nopen", [1...2]),
    ])
    func blockEndsWhereItsMarkupEnds(markdown: String, lines: [ClosedRange<Int>]) {
        #expect(MarkdownHTML.blocks(markdown).map(\.lines) == lines)
    }
}
