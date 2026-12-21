import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct CardHTMLTests {
    @Test func removesScriptsHandlersAndExternalResources() {
        let html = #"<h3>Perfekt</h3><div class="rule" onclick="steal()">haben + <b>Partizip</b></div><script>alert(1)</script><img src="https://evil.example/x.png"><a href="https://evil.example">Link</a><iframe src="https://evil.example"></iframe>"#
        let clean = CardHTML.sanitize(html).replacingOccurrences(of: "\n", with: "")
        #expect(!clean.contains("script"))
        #expect(!clean.contains("alert"))
        #expect(!clean.contains("onclick"))
        #expect(!clean.contains("evil.example"))
        #expect(!clean.contains("<img"))
        #expect(!clean.contains("<a"))
        #expect(!clean.contains("iframe"))
        #expect(clean.contains(#"<div class="rule">haben + <b>Partizip</b></div>"#))
        #expect(clean.contains("Link"))
        #expect(clean.hasPrefix("<h3>Perfekt"))
    }

    @Test func keepsOnlyKnownClassesAndEscapesText() {
        let clean = CardHTML.sanitize(#"<div class="fix evil"><span class="wrong" style="color:red">ich habe gegangen</span> → <span class="right">ich bin gegangen</span></div><p>1 &lt; 2</p>"#).replacingOccurrences(of: "\n", with: "")
        #expect(clean.contains(#"<div class="fix"><span class="wrong">ich habe gegangen</span>"#))
        #expect(clean.contains(#"<span class="right">ich bin gegangen</span>"#))
        #expect(!clean.contains("style"))
        #expect(clean.contains("1 &lt; 2"))
    }

    @Test func styleBlocksAndEmptyInput() {
        #expect(CardHTML.sanitize("") == "")
        #expect(!CardHTML.sanitize("<style>body{background:url(https://x)}</style><p>a</p>").contains("background"))
    }
}
