import Foundation
import Testing
@testable import PrepvoxCore

private func sse(_ events: [String]) -> String {
    events.map { "event: x\ndata: \($0)\n\n" }.joined()
}

private func delta(_ text: String) -> String {
    #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"\#(text)"}}"#
}

private func stop(_ reason: String) -> String {
    #"{"type":"message_delta","delta":{"stop_reason":"\#(reason)"}}"#
}

private let history = [
    Message(role: .user, content: "[Interview starts]"),
    Message(role: .assistant, content: "Hello!"),
    Message(role: .user, content: "Hi\n\n<time>Elapsed 0:10 of 30:00.</time>"),
]

extension NetworkTests {
    @Suite struct LLMInterviewerTests {
        private func interviewer(body: String) -> LLMInterviewer {
            let session = StubURLProtocol.session { request in
                (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
            let client = ClaudeClient(apiKey: "sk-test", session: session, sleep: { _ in })
            return LLMInterviewer(client: client, model: ModelChoice(provider: .anthropic, model: "claude-sonnet-5-5", effort: .low), system: "You are an interviewer.")
        }

        @Test func interviewerRequestShape() async throws {
            let interviewer = interviewer(body: sse([delta("Hi"), stop("end_turn")]))
            for try await _ in interviewer.reply(to: history) {}
            let data = try #require(StubURLProtocol.requests.first?.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(json["model"] as? String == "claude-sonnet-5-5")
            #expect((json["output_config"] as? [String: Any])?["effort"] as? String == "low")
            #expect((json["thinking"] as? [String: Any])?["type"] as? String == "between_tools")
            #expect(json["stream"] as? Bool == true)
            #expect(json["max_tokens"] as? Int == 8192)
            #expect(json["system"] as? String == "You are an interviewer.")
            let messages = try #require(json["messages"] as? [[String: Any]])
            #expect(messages.map { $0["role"] as? String } == ["user", "assistant", "user"])
            #expect(messages.map { $0["content"] as? String } == history.map(\.content))
        }

        @Test func yieldsTextDeltas() async throws {
            let interviewer = interviewer(body: sse([delta("Hel"), delta("lo"), stop("end_turn")]))
            var chunks: [String] = []
            for try await chunk in interviewer.reply(to: history) { chunks.append(chunk) }
            #expect(chunks == ["Hel", "lo"])
        }

        @Test func truncatedReplyThrows() async {
            let interviewer = interviewer(body: sse([delta("Tell me about"), stop("max_tokens")]))
            await #expect(throws: LLMError.decoding("max_tokens")) {
                for try await _ in interviewer.reply(to: history) {}
            }
        }

        @Test func refusalThrows() async {
            let interviewer = interviewer(body: sse([delta("No"), stop("refusal")]))
            var chunks: [String] = []
            var failure: Error?
            do {
                for try await chunk in interviewer.reply(to: history) { chunks.append(chunk) }
            } catch {
                failure = error
            }
            #expect(chunks == ["No"])
            guard case .refusal(nil)? = failure as? LLMError else {
                Issue.record("expected refusal, got \(String(describing: failure))")
                return
            }
        }
    }
}
