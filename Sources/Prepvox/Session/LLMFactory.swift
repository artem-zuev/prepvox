import Foundation
import PrepvoxCore

struct LLMSetupError: Error {
    let message: String
}

enum LLMRole {
    case background, live
}

extension LLMProvider {
    var isCLI: Bool { self == .claudeCLI || self == .codexCLI }
}

extension AppSettings {
    func model(for role: LLMRole) -> ModelChoice {
        role == .background ? backgroundModel : liveModel
    }
}

extension AppState {
    func llmClient(for role: LLMRole) throws -> any LLMClient {
        let choice = settings.model(for: role)
        if choice.model.isEmpty, !choice.provider.isCLI {
            let roleName = role == .background ? String(localized: "plans, feedback and lessons") : String(localized: "the live interview")
            throw LLMSetupError(message: String(localized: "Choose a model for \(roleName) in Settings → Models"))
        }
        switch choice.provider {
        case .anthropic:
            guard let key = Keychain.get(Keychain.anthropicAccount), !key.isEmpty else {
                throw LLMSetupError(message: String(localized: "Add your Anthropic API key in Settings → Models"))
            }
            return AnthropicClient(apiKey: key)
        case .openAICompatible:
            return try openAICompatibleClient()
        case .ollama:
            return try ollamaClient()
        case .claudeCLI:
            return try claudeCLIClient()
        case .codexCLI:
            return try codexCLIClient()
        }
    }

    func openAICompatibleClient() throws -> OpenAICompatibleClient {
        let url = try serverURL(settings.providers.openAIBaseURL, provider: .openAICompatible)
        return OpenAICompatibleClient(baseURL: url, apiKey: OpenAICompatibleClient.keyAccount(for: url).flatMap(Keychain.get))
    }

    func ollamaClient() throws -> OllamaClient {
        OllamaClient(baseURL: try serverURL(settings.providers.ollamaBaseURL, provider: .ollama),
                     contextLength: settings.providers.ollamaContextLength)
    }

    func claudeCLIClient() throws -> ClaudeCLIClient {
        guard let executable = CLILocator.find("claude", configured: settings.providers.claudeCLIPath) else {
            throw LLMError.cliNotFound("claude")
        }
        return ClaudeCLIClient(executable: executable)
    }

    func codexCLIClient() throws -> CodexCLIClient {
        guard let executable = CLILocator.find("codex", configured: settings.providers.codexCLIPath) else {
            throw LLMError.cliNotFound("codex")
        }
        return CodexCLIClient(executable: executable)
    }

    private func serverURL(_ text: String, provider: LLMProvider) throws -> URL {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespaces)), url.scheme == "http" || url.scheme == "https" else {
            throw LLMSetupError(message: String(localized: "Set the \(provider.title) address in Settings → Models"))
        }
        return url
    }
}
