import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct ClaudeCLIClientTests {
    @Test func chatArguments() throws {
        let arguments = try ClaudeCLIClient.arguments(for: chatRequest, systemPromptFile: URL(fileURLWithPath: "/tmp/system.txt"))
        #expect(arguments == ["-p", "--tools", "", "--safe-mode", "--setting-sources", "", "--strict-mcp-config",
                              "--no-session-persistence", "--system-prompt-file", "/tmp/system.txt",
                              "--model", "claude-sonnet-5-5", "--effort", "low",
                              "--output-format", "stream-json", "--verbose", "--include-partial-messages"])
    }

    @Test func structuredArgumentsUseJSONSchemaAndSkipEmptyModel() throws {
        let arguments = try ClaudeCLIClient.arguments(for: structuredRequest, systemPromptFile: URL(fileURLWithPath: "/tmp/system.txt"))
        #expect(!arguments.contains("--model"))
        #expect(Array(arguments.suffix(4)) == ["--output-format", "json", "--json-schema",
                                               #"{"properties":{"url":{"type":"string"}},"type":"object"}"#])
    }

    @Test func parsesStreamJSON() throws {
        let events = try claudeStreamSample.flatMap(ClaudeCLIClient.events(fromLine:))
        #expect(events == [.textDelta("Hel"), .textDelta("lo"), .stop(.finished), .stop(.finished)])
    }

    @Test func parsesStructuredOutput() throws {
        let line = #"{"type":"result","subtype":"success","is_error":false,"result":"{…}","structured_output":{"b":[1],"a":"x/y"}}"#
        #expect(try ClaudeCLIClient.events(fromLine: line) == [.textDelta(#"{"a":"x/y","b":[1]}"#), .stop(.finished)])
    }

    @Test func mapsResultErrors() {
        let signedOut = #"{"type":"result","is_error":true,"api_error_status":null,"result":"Not logged in · Please run /login"}"#
        let limit = #"{"type":"result","is_error":true,"api_error_status":429,"result":"Rate limited"}"#
        let model = #"{"type":"result","is_error":true,"api_error_status":404,"result":"There's an issue with the selected model"}"#
        #expect(throws: LLMError.notSignedIn("Not logged in · Please run /login")) { try ClaudeCLIClient.events(fromLine: signedOut) }
        #expect(throws: LLMError.rateLimited("Rate limited")) { try ClaudeCLIClient.events(fromLine: limit) }
        #expect(throws: LLMError.stream("There's an issue with the selected model")) { try ClaudeCLIClient.events(fromLine: model) }
    }

    @Test func ignoresNonJSONLines() throws {
        #expect(try ClaudeCLIClient.events(fromLine: "[claude-code:warning] something").isEmpty)
    }
}
