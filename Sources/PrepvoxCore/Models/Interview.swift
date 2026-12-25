import Foundation

public struct InterviewSetup: Codable, Equatable, Sendable {
    public var title: String
    public var vacancy: String
    public var resume: String
    public var interviewLanguage: String
    public var nativeLanguage: String
    public var durationMinutes: Int

    public init(title: String, vacancy: String, resume: String, interviewLanguage: String, nativeLanguage: String, durationMinutes: Int) {
        self.title = title
        self.vacancy = vacancy
        self.resume = resume
        self.interviewLanguage = interviewLanguage
        self.nativeLanguage = nativeLanguage
        self.durationMinutes = durationMinutes
    }

    public var isInNativeLanguage: Bool {
        Self.isSameLanguage(interviewLanguage, nativeLanguage)
    }

    public static func isSameLanguage(_ first: String, _ second: String) -> Bool {
        Locale(identifier: first).language.languageCode == Locale(identifier: second).language.languageCode
    }
}

public enum Speaker: String, Codable, Sendable { case interviewer, candidate }

public enum InterviewStatus: String, Codable, Sendable { case draft, inProgress, interrupted, finished }

public struct TimedWord: Codable, Equatable, Sendable {
    public var text: String
    public var start: TimeInterval
    public var end: TimeInterval
    public var confidence: Double?

    public init(text: String, start: TimeInterval, end: TimeInterval, confidence: Double?) {
        self.text = text
        self.start = start
        self.end = end
        self.confidence = confidence
    }
}

struct TurnTimings: Codable, Equatable, Sendable {
    var lastVoiceAt: TimeInterval?
    var finalTextAt: TimeInterval?
    var firstTokenAt: TimeInterval?
    var firstAudioAt: TimeInterval?

    init(lastVoiceAt: TimeInterval?, finalTextAt: TimeInterval?, firstTokenAt: TimeInterval?, firstAudioAt: TimeInterval?) {
        self.lastVoiceAt = lastVoiceAt
        self.finalTextAt = finalTextAt
        self.firstTokenAt = firstTokenAt
        self.firstAudioAt = firstAudioAt
    }
}

public struct Turn: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var speaker: Speaker
    public var text: String
    public var translation: String?
    public var startedAt: TimeInterval
    public var endedAt: TimeInterval
    public var interrupted: Bool
    public var audioFile: String?
    public var words: [TimedWord]?
    var timings: TurnTimings?

    init(id: Int, speaker: Speaker, text: String, translation: String?, startedAt: TimeInterval, endedAt: TimeInterval, interrupted: Bool, audioFile: String?, words: [TimedWord]?, timings: TurnTimings?) {
        self.id = id
        self.speaker = speaker
        self.text = text
        self.translation = translation
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.interrupted = interrupted
        self.audioFile = audioFile
        self.words = words
        self.timings = timings
    }
}

public struct Interview: Codable, Identifiable, Sendable {
    public var id: UUID
    public var createdAt: Date
    public var setup: InterviewSetup
    public var status: InterviewStatus
    public var plan: InterviewPlan?
    public var turns: [Turn]
    public var report: FeedbackReport?
    public var course: CourseLink?
    public var practice: Practice?
    public var display: SessionDisplay?

    public init(id: UUID, createdAt: Date, setup: InterviewSetup, status: InterviewStatus, plan: InterviewPlan?, turns: [Turn], report: FeedbackReport?, course: CourseLink? = nil, practice: Practice? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.setup = setup
        self.status = status
        self.plan = plan
        self.turns = turns
        self.report = report
        self.course = course
        self.practice = practice
    }
}

extension Interview {
    public var hasAnswers: Bool {
        turns.contains { $0.speaker == .candidate && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    public var isReviewable: Bool {
        hasAnswers && (course == nil || status == .finished)
    }
}
