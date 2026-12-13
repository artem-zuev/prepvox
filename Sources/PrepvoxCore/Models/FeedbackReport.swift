public enum FeedbackCategory: String, Codable, Sendable {
    case grammar, wording, vocabulary, technical, fluency
    case possiblePronunciation = "possible_pronunciation"
}

public struct FeedbackItem: Codable, Equatable, Sendable {
    public var turnId: Int
    public var quote: String
    public var category: FeedbackCategory
    public var issue: String
    public var betterVersion: String
    public var explanation: String

    public init(turnId: Int, quote: String, category: FeedbackCategory, issue: String, betterVersion: String, explanation: String) {
        self.turnId = turnId
        self.quote = quote
        self.category = category
        self.issue = issue
        self.betterVersion = betterVersion
        self.explanation = explanation
    }

    enum CodingKeys: String, CodingKey {
        case turnId = "turn_id"
        case quote, category, issue
        case betterVersion = "better_version"
        case explanation
    }
}

public struct FeedbackReport: Codable, Equatable, Sendable {
    public var summary: String
    public var strengths: [String]
    public var items: [FeedbackItem]
    public var focusAreas: [String]

    public init(summary: String, strengths: [String], items: [FeedbackItem], focusAreas: [String]) {
        self.summary = summary
        self.strengths = strengths
        self.items = items
        self.focusAreas = focusAreas
    }

    enum CodingKeys: String, CodingKey {
        case summary, strengths, items
        case focusAreas = "focus_areas"
    }
}
