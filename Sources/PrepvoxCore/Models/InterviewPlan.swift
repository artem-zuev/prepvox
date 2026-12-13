public struct PlanBlock: Codable, Equatable, Sendable {
    public var title: String
    public var goal: String
    public var minutes: Int
    public var sampleQuestions: [String]

    public init(title: String, goal: String, minutes: Int, sampleQuestions: [String]) {
        self.title = title
        self.goal = goal
        self.minutes = minutes
        self.sampleQuestions = sampleQuestions
    }

    enum CodingKeys: String, CodingKey {
        case title, goal, minutes
        case sampleQuestions = "sample_questions"
    }
}

public struct InterviewPlan: Codable, Equatable, Sendable {
    public var blocks: [PlanBlock]
    public var openingLine: String

    public init(blocks: [PlanBlock], openingLine: String) {
        self.blocks = blocks
        self.openingLine = openingLine
    }

    enum CodingKeys: String, CodingKey {
        case blocks
        case openingLine = "opening_line"
    }
}

extension InterviewPlan {
    public static let jsonSchema: JSONValue = [
        "type": "object",
        "properties": [
            "blocks": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "goal": ["type": "string"],
                        "minutes": ["type": "integer"],
                        "sample_questions": ["type": "array", "items": ["type": "string"]],
                    ],
                    "required": ["title", "goal", "minutes", "sample_questions"],
                    "additionalProperties": false,
                ],
            ],
            "opening_line": ["type": "string"],
        ],
        "required": ["blocks", "opening_line"],
        "additionalProperties": false,
    ]
}
