import Foundation

public enum BlockKind: String, Codable, Sendable { case theory, practice, conversation }

public struct PlanBlock: Codable, Equatable, Sendable {
    public var title: String
    public var goal: String
    public var minutes: Int
    public var sampleQuestions: [String]
    public var kind: BlockKind?
    public var card: String?

    public init(title: String, goal: String, minutes: Int, sampleQuestions: [String], kind: BlockKind? = nil, card: String? = nil) {
        self.title = title
        self.goal = goal
        self.minutes = minutes
        self.sampleQuestions = sampleQuestions
        self.kind = kind
        self.card = card
    }

    enum CodingKeys: String, CodingKey {
        case title, goal, minutes, kind, card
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
    public static let jsonSchema = schema(blockProperties: [:])
    public static let lessonSchema = schema(blockProperties: [
        "kind": ["type": "string", "enum": ["theory", "practice", "conversation"]],
        "card": ["type": "string"],
    ])

    private static func schema(blockProperties extra: KeyValuePairs<String, JSONValue>) -> JSONValue {
        var properties: [String: JSONValue] = [
            "title": ["type": "string"],
            "goal": ["type": "string"],
            "minutes": ["type": "integer"],
            "sample_questions": ["type": "array", "items": ["type": "string"]],
        ]
        var required: [JSONValue] = ["title", "goal", "minutes", "sample_questions"]
        for (key, value) in extra {
            properties[key] = value
            required.append(.string(key))
        }
        return [
            "type": "object",
            "properties": [
                "blocks": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": .object(properties),
                        "required": .array(required),
                        "additionalProperties": false,
                    ],
                ],
                "opening_line": ["type": "string"],
            ],
            "required": ["blocks", "opening_line"],
            "additionalProperties": false,
        ]
    }

    public func blockIndex(at elapsed: TimeInterval) -> Int? {
        var end: TimeInterval = 0
        for (index, block) in blocks.enumerated() {
            end += TimeInterval(block.minutes * 60)
            if end > elapsed { return index }
        }
        return blocks.indices.last
    }

    public var cardBlocks: [Int] { blocks.indices.filter { blocks[$0].card != nil } }

    public func cardIndex(at elapsed: TimeInterval) -> Int? {
        let cards = cardBlocks
        guard !cards.isEmpty, let current = blockIndex(at: elapsed) else { return nil }
        return cards.lastIndex { $0 <= current } ?? 0
    }
}
