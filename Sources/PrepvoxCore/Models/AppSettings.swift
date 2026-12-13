import Foundation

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

    public init() {}
}
