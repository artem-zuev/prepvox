import Foundation
import PrepvoxCore

enum ElevenLabsErrorMessage {
    static func text(for error: Error) -> String {
        guard let error = error as? ElevenLabsError else { return error.localizedDescription }
        if let detail = error.detail { return String(localized: "ElevenLabs: \(detail)") }
        return switch error {
        case .http(401, _): String(localized: "ElevenLabs rejected the key. Check it and save it again.")
        case .http(let status, _): String(localized: "ElevenLabs error (HTTP \(status)).")
        case .socket(let message): String(localized: "ElevenLabs error: \(message)")
        }
    }
}
