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

public struct AppSettings: Codable, Equatable, Sendable {
    public var planModel = "claude-opus-5-5"
    public var interviewModel = "claude-sonnet-5-5"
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
        transcriptMode = try container.decodeIfPresent(TranscriptMode.self, forKey: .transcriptMode) ?? defaults.transcriptMode
        interviewerPrompt = try container.decodeIfPresent(String.self, forKey: .interviewerPrompt) ?? defaults.interviewerPrompt
        elevenLabsVoiceId = try container.decodeIfPresent(String.self, forKey: .elevenLabsVoiceId)
        elevenLabsVoicePersona = try? container.decodeIfPresent(VoicePersona.self, forKey: .elevenLabsVoicePersona)
        appLanguage = try container.decodeIfPresent(AppLanguage.self, forKey: .appLanguage) ?? defaults.appLanguage
        inputDeviceUID = try container.decodeIfPresent(String.self, forKey: .inputDeviceUID)
        outputDeviceUID = try container.decodeIfPresent(String.self, forKey: .outputDeviceUID)
    }
}
