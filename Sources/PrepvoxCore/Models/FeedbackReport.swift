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

    init(turnId: Int, quote: String, category: FeedbackCategory, issue: String, betterVersion: String, explanation: String) {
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

public enum AnswerRating: String, Codable, Sendable {
    case strong, partial, weak, incorrect
}

public struct AnswerReview: Codable, Equatable, Sendable {
    public var turnId: Int
    public var question: String
    public var rating: AnswerRating
    public var analysis: String
    public var strongAnswer: String

    init(turnId: Int, question: String, rating: AnswerRating, analysis: String, strongAnswer: String) {
        self.turnId = turnId
        self.question = question
        self.rating = rating
        self.analysis = analysis
        self.strongAnswer = strongAnswer
    }

    enum CodingKeys: String, CodingKey {
        case turnId = "turn_id"
        case question, rating, analysis
        case strongAnswer = "strong_answer"
    }
}

public struct FeedbackReport: Codable, Equatable, Sendable {
    public var summary: String
    public var strengths: [String]
    public var items: [FeedbackItem]
    public var focusAreas: [String]
    public var answers: [AnswerReview]?

    init(summary: String, strengths: [String], items: [FeedbackItem], focusAreas: [String], answers: [AnswerReview]? = nil) {
        self.summary = summary
        self.strengths = strengths
        self.items = items
        self.focusAreas = focusAreas
        self.answers = answers
    }

    enum CodingKeys: String, CodingKey {
        case summary, strengths, items
        case focusAreas = "focus_areas"
        case answers
    }
}

extension FeedbackReport {
    static let jsonSchema = schema(categories: ["grammar", "wording", "vocabulary", "technical", "fluency", "possible_pronunciation"], reviewsAnswers: true)
    static let nativeLanguageSchema = schema(categories: ["wording", "technical", "fluency"], reviewsAnswers: true)
    static let lessonSchema = schema(categories: ["grammar", "wording", "vocabulary", "fluency", "possible_pronunciation"], reviewsAnswers: false)

    private static let answersSchema: JSONValue = [
        "type": "array",
        "items": [
            "type": "object",
            "properties": [
                "turn_id": ["type": "integer"],
                "question": ["type": "string"],
                "rating": ["type": "string", "enum": ["strong", "partial", "weak", "incorrect"]],
                "analysis": ["type": "string"],
                "strong_answer": ["type": "string"],
            ],
            "required": ["turn_id", "question", "rating", "analysis", "strong_answer"],
            "additionalProperties": false,
        ],
    ]

    private static func schema(categories: JSONValue, reviewsAnswers: Bool) -> JSONValue {
        var properties: [String: JSONValue] = [
            "summary": ["type": "string"],
            "strengths": ["type": "array", "items": ["type": "string"]],
            "items": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "turn_id": ["type": "integer"],
                        "quote": ["type": "string"],
                        "category": ["type": "string", "enum": categories],
                        "issue": ["type": "string"],
                        "better_version": ["type": "string"],
                        "explanation": ["type": "string"],
                    ],
                    "required": ["turn_id", "quote", "category", "issue", "better_version", "explanation"],
                    "additionalProperties": false,
                ],
            ],
            "focus_areas": ["type": "array", "items": ["type": "string"]],
        ]
        var required: [JSONValue] = ["summary", "strengths", "items", "focus_areas"]
        if reviewsAnswers {
            properties["answers"] = answersSchema
            required.append("answers")
        }
        return ["type": "object", "properties": .object(properties), "required": .array(required), "additionalProperties": false]
    }
}
