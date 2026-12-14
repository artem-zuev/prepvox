import Foundation
import PrepvoxCore

enum ClaudeErrorMessage {
    static func text(for error: Error) -> String {
        switch error as? ClaudeError {
        case .http(401, _): String(localized: "Invalid Anthropic API key")
        case .http(let status, let body): apiErrorMessage(status: status, body: body)
        case .refusal: String(localized: "Claude declined to prepare this interview")
        case .decoding: String(localized: "Unexpected response from Claude")
        case .stream(let message): String(localized: "Claude stream error: \(message)")
        default: error.localizedDescription
        }
    }

    private static func apiErrorMessage(status: Int, body: String) -> String {
        struct Envelope: Decodable {
            struct Detail: Decodable { let message: String }
            let error: Detail
        }
        let base = String(localized: "Claude API error (HTTP \(status))")
        guard let detail = try? JSONDecoder().decode(Envelope.self, from: Data(body.utf8)) else { return base }
        return "\(base): \(detail.error.message)"
    }
}
