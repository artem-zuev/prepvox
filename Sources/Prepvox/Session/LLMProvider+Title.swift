import Foundation
import PrepvoxCore

extension LLMProvider {
    var isCLI: Bool { self == .claudeCLI || self == .codexCLI }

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
