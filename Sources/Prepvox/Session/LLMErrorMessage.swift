import Foundation
import PrepvoxCore

enum LLMErrorMessage {
    static func text(for error: Error, provider: LLMProvider) -> String {
        if let setup = error as? LLMSetupError { return setup.message }
        let name = provider.title
        return switch error as? LLMError {
        case .http(401, _): String(localized: "\(name) rejected the API key")
        case .http(let status, let body): apiErrorMessage(name: name, status: status, body: body)
        case .refusal: String(localized: "The model declined this request")
        case .decoding("max_tokens"): String(localized: "The model's answer hit the length limit")
        case .decoding: String(localized: "Unexpected response from the model")
        case .stream(let message): String(localized: "\(name) error: \(message)")
        case .incomplete: String(localized: "\(name) stopped before finishing the answer")
        case .cliNotFound: String(localized: "\(name) not found. Install it or set its path in Settings → Models.")
        case .notSignedIn: provider == .codexCLI
            ? String(localized: "Codex is not signed in. Run “codex login” in Terminal.")
            : String(localized: "Claude Code is not signed in. Run “claude auth login” in Terminal.")
        case .rateLimited(let message): String(localized: "\(name) usage limit reached: \(message)")
        case nil: error.localizedDescription
        }
    }

    private static func apiErrorMessage(name: String, status: Int, body: String) -> String {
        struct Envelope: Decodable {
            struct Detail: Decodable { let message: String }
            let error: Detail
        }
        struct Plain: Decodable {
            let error: String
        }
        let base = String(localized: "\(name) error (HTTP \(status))")
        let data = Data(body.utf8)
        guard let detail = (try? JSONDecoder().decode(Envelope.self, from: data))?.error.message
                ?? (try? JSONDecoder().decode(Plain.self, from: data))?.error else { return base }
        return "\(base): \(detail)"
    }
}

extension CLICheck {
    func problem(provider: LLMProvider) -> String? {
        switch self {
        case .signedIn: nil
        case .signedOut: LLMErrorMessage.text(for: LLMError.notSignedIn(""), provider: provider)
        case .notFound: LLMErrorMessage.text(for: LLMError.cliNotFound(""), provider: provider)
        case .failed(let message): String(localized: "\(provider.title) does not start: \(message)")
        }
    }
}

extension LLMProvider {
    var title: String {
        switch self {
        case .anthropic: String(localized: "Anthropic API")
        case .openAICompatible: String(localized: "LM Studio / OpenAI-compatible server")
        case .ollama: "Ollama"
        case .claudeCLI: String(localized: "Claude CLI")
        case .codexCLI: String(localized: "Codex CLI")
        }
    }
}
