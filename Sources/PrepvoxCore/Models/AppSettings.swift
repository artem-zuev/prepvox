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

public struct AppSettings: Codable, Equatable, Sendable {
    public var planModel = "claude-opus-5-5"
    public var interviewModel = "claude-sonnet-5-5"
    public var interviewLanguage = "en-US"
    public var nativeLanguage = "ru"
    public var durationMinutes = 30
    public var silenceToPrefetch: TimeInterval = 1.0
    public var silenceToCommit: TimeInterval = 3.0
    public var vadSensitivity = 0.5
    public var showTranslation = true
    public var interviewerPrompt = Prompts.defaultInterviewer
    public var elevenLabsVoiceId: String?
    public var appLanguage = AppLanguage.system
    public var inputDeviceUID: String?
    public var outputDeviceUID: String?

    public init() {}

    public init(from decoder: Decoder) throws {
        let defaults = AppSettings()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        planModel = try container.decodeIfPresent(String.self, forKey: .planModel) ?? defaults.planModel
        interviewModel = try container.decodeIfPresent(String.self, forKey: .interviewModel) ?? defaults.interviewModel
        interviewLanguage = try container.decodeIfPresent(String.self, forKey: .interviewLanguage) ?? defaults.interviewLanguage
        nativeLanguage = try container.decodeIfPresent(String.self, forKey: .nativeLanguage) ?? defaults.nativeLanguage
        durationMinutes = try container.decodeIfPresent(Int.self, forKey: .durationMinutes) ?? defaults.durationMinutes
        silenceToPrefetch = try container.decodeIfPresent(TimeInterval.self, forKey: .silenceToPrefetch) ?? defaults.silenceToPrefetch
        silenceToCommit = try container.decodeIfPresent(TimeInterval.self, forKey: .silenceToCommit) ?? defaults.silenceToCommit
        vadSensitivity = try container.decodeIfPresent(Double.self, forKey: .vadSensitivity) ?? defaults.vadSensitivity
        showTranslation = try container.decodeIfPresent(Bool.self, forKey: .showTranslation) ?? defaults.showTranslation
        interviewerPrompt = try container.decodeIfPresent(String.self, forKey: .interviewerPrompt) ?? defaults.interviewerPrompt
        elevenLabsVoiceId = try container.decodeIfPresent(String.self, forKey: .elevenLabsVoiceId)
        appLanguage = try container.decodeIfPresent(AppLanguage.self, forKey: .appLanguage) ?? defaults.appLanguage
        inputDeviceUID = try container.decodeIfPresent(String.self, forKey: .inputDeviceUID)
        outputDeviceUID = try container.decodeIfPresent(String.self, forKey: .outputDeviceUID)
    }
}
