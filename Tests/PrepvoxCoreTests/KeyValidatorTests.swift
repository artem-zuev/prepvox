import Foundation
import Testing
@testable import PrepvoxCore

private func respond(_ status: Int) -> @Sendable (URLRequest) throws -> (HTTPURLResponse, Data) {
    { request in
        (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data())
    }
}

extension NetworkTests {
    @Suite struct KeyValidatorTests {
        @Test func anthropicValid() async {
            let session = StubURLProtocol.session(handler: respond(200))
            let result = await KeyValidator(session: session).checkAnthropic("sk-test")
            #expect(result == .valid)
            let request = StubURLProtocol.requests[0]
            #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/models")
            #expect(request.httpMethod == "GET")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "sk-test")
            #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        }

        @Test func anthropicInvalid() async {
            let session = StubURLProtocol.session(handler: respond(401))
            #expect(await KeyValidator(session: session).checkAnthropic("k") == .invalid)
        }

        @Test func elevenLabsValid() async {
            let session = StubURLProtocol.session(handler: respond(200))
            let result = await KeyValidator(session: session).checkElevenLabs("xi-test")
            #expect(result == .valid)
            let request = StubURLProtocol.requests[0]
            #expect(request.url?.absoluteString == "https://api.elevenlabs.io/v1/user")
            #expect(request.value(forHTTPHeaderField: "xi-api-key") == "xi-test")
        }

        @Test func elevenLabsInvalid() async {
            let session = StubURLProtocol.session(handler: respond(401))
            #expect(await KeyValidator(session: session).checkElevenLabs("k") == .invalid)
        }

        @Test func elevenLabsScopedKeyIsValid() async {
            let session = StubURLProtocol.session(handler: respond(403))
            #expect(await KeyValidator(session: session).checkElevenLabs("k") == .valid)
        }

        @Test func unreachableOn500() async {
            let session = StubURLProtocol.session(handler: respond(500))
            #expect(await KeyValidator(session: session).checkAnthropic("k") == .unreachable("HTTP 500"))
        }

        @Test func unreachableOnNetworkError() async {
            let session = StubURLProtocol.session { _ in throw URLError(.notConnectedToInternet) }
            let result = await KeyValidator(session: session).checkAnthropic("k")
            guard case .unreachable = result else {
                Issue.record("expected unreachable, got \(result)")
                return
            }
        }
    }
}
