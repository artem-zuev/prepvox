import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct CLITranscriptTests {
    @Test func singleMessageIsSentAsIs() {
        #expect(CLITranscript.prompt(for: [Message(role: .user, content: "plan")]) == "plan")
    }

    @Test func historyIsATaggedTranscript() {
        let prompt = CLITranscript.prompt(for: chatRequest.messages)
        #expect(prompt.contains("<user>\n[Interview starts]\n</user>\n\n<assistant>\nHello!\n</assistant>\n\n<user>\nHi\n</user>"))
        #expect(prompt.hasSuffix("Write only your next reply as the assistant, without tags."))
    }

    @Test func locatorUsesConfiguredPath() {
        #expect(CLILocator.find("claude", configured: "/bin/sh")?.path == "/bin/sh")
        #expect(CLILocator.find("claude", configured: "/nonexistent/claude") == nil)
    }
}
