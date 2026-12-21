import Foundation

public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system, english

    public var localeIdentifier: String? {
        switch self {
        case .system: nil
        case .english: "en"
        }
    }
}

public enum TranscriptMode: String, Codable, CaseIterable, Sendable {
    case both, original, translation, off
}

public struct SessionDisplay: Codable, Equatable, Sendable {
    public var transcriptMode: TranscriptMode
    public var showsLastReply: Bool

    public init(transcriptMode: TranscriptMode, showsLastReply: Bool = true) {
        self.transcriptMode = transcriptMode
        self.showsLastReply = showsLastReply
    }
}

public enum LLMProvider: String, Codable, CaseIterable, Sendable {
    case anthropic, openAICompatible, ollama, claudeCLI, codexCLI
}

public enum LLMEffort: String, Codable, CaseIterable, Sendable {
    case low, medium, high
}

public struct ModelChoice: Codable, Equatable, Sendable {
    public var provider: LLMProvider
    public var model: String
    public var effort: LLMEffort

    public init(provider: LLMProvider, model: String, effort: LLMEffort) {
        self.provider = provider
        self.model = model
        self.effort = effort
    }
}

public struct ProviderSettings: Codable, Equatable, Sendable {
    public var openAIBaseURL = "http://localhost:1234/v1"
    public var ollamaBaseURL = "http://localhost:11434"
    public var ollamaContextLength = 32768
    public var claudeCLIPath = ""
    public var codexCLIPath = ""

    public init() {}

    public init(from decoder: Decoder) throws {
        let defaults = ProviderSettings()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        openAIBaseURL = try container.decodeIfPresent(String.self, forKey: .openAIBaseURL) ?? defaults.openAIBaseURL
        ollamaBaseURL = try container.decodeIfPresent(String.self, forKey: .ollamaBaseURL) ?? defaults.ollamaBaseURL
        ollamaContextLength = try container.decodeIfPresent(Int.self, forKey: .ollamaContextLength) ?? defaults.ollamaContextLength
        claudeCLIPath = try container.decodeIfPresent(String.self, forKey: .claudeCLIPath) ?? defaults.claudeCLIPath
        codexCLIPath = try container.decodeIfPresent(String.self, forKey: .codexCLIPath) ?? defaults.codexCLIPath
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var backgroundModel = ModelChoice(provider: .anthropic, model: "claude-opus-5-5", effort: .high)
    public var liveModel = ModelChoice(provider: .anthropic, model: "claude-sonnet-5-5", effort: .low)
    public var providers = ProviderSettings()
    public var interviewLanguage = "en-US"
    public var nativeLanguage = "ru"
    public var durationMinutes = 30
    public var silenceToPrefetch: TimeInterval = 1.0
    public var silenceToCommit: TimeInterval = 3.0
    public var vadSensitivity = 0.5
    public var transcriptMode = TranscriptMode.both
    public var interviewerPrompt = Prompts.defaultInterviewer
    public var elevenLabsVoiceId: String?
    public var elevenLabsVoicePersona: VoicePersona?
    public var appLanguage = AppLanguage.system
    public var inputDeviceUID: String?
    public var outputDeviceUID: String?

    public init() {}

    private enum LegacyKeys: String, CodingKey {
        case planModel, interviewModel
    }

    public init(from decoder: Decoder) throws {
        let defaults = AppSettings()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        backgroundModel = (try? container.decodeIfPresent(ModelChoice.self, forKey: .backgroundModel))
            ?? (try? legacy.decodeIfPresent(String.self, forKey: .planModel)).map { ModelChoice(provider: .anthropic, model: $0, effort: .high) }
            ?? defaults.backgroundModel
        liveModel = (try? container.decodeIfPresent(ModelChoice.self, forKey: .liveModel))
            ?? (try? legacy.decodeIfPresent(String.self, forKey: .interviewModel)).map { ModelChoice(provider: .anthropic, model: $0, effort: .low) }
            ?? defaults.liveModel
        providers = (try? container.decodeIfPresent(ProviderSettings.self, forKey: .providers)) ?? defaults.providers
        interviewLanguage = try container.decodeIfPresent(String.self, forKey: .interviewLanguage) ?? defaults.interviewLanguage
        nativeLanguage = try container.decodeIfPresent(String.self, forKey: .nativeLanguage) ?? defaults.nativeLanguage
        durationMinutes = try container.decodeIfPresent(Int.self, forKey: .durationMinutes) ?? defaults.durationMinutes
        silenceToPrefetch = try container.decodeIfPresent(TimeInterval.self, forKey: .silenceToPrefetch) ?? defaults.silenceToPrefetch
        silenceToCommit = try container.decodeIfPresent(TimeInterval.self, forKey: .silenceToCommit) ?? defaults.silenceToCommit
        vadSensitivity = try container.decodeIfPresent(Double.self, forKey: .vadSensitivity) ?? defaults.vadSensitivity
        transcriptMode = try container.decodeIfPresent(TranscriptMode.self, forKey: .transcriptMode) ?? defaults.transcriptMode
        interviewerPrompt = try container.decodeIfPresent(String.self, forKey: .interviewerPrompt) ?? defaults.interviewerPrompt
        elevenLabsVoiceId = try container.decodeIfPresent(String.self, forKey: .elevenLabsVoiceId)
        elevenLabsVoicePersona = try? container.decodeIfPresent(VoicePersona.self, forKey: .elevenLabsVoicePersona)
        appLanguage = try container.decodeIfPresent(AppLanguage.self, forKey: .appLanguage) ?? defaults.appLanguage
        inputDeviceUID = try container.decodeIfPresent(String.self, forKey: .inputDeviceUID)
        outputDeviceUID = try container.decodeIfPresent(String.self, forKey: .outputDeviceUID)
    }
}
