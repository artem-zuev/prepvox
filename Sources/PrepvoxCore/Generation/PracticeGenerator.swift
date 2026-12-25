public struct PracticeGenerator: Sendable {
    private static let maxQuestionsPerTopic = 3

    private let client: any LLMClient
    private let model: ModelChoice

    public init(client: any LLMClient, model: ModelChoice) {
        self.client = client
        self.model = model
    }

    public func makePlan(setup: InterviewSetup, source: PracticeSource, material: String?) async throws -> PracticePlan {
        let request = MessageRequest(
            model: model.model, maxTokens: 64000, system: Prompts.practicePlanSystem,
            messages: [Message(role: .user, content: Prompts.practicePlanInstruction(setup: setup, source: source, material: material))],
            effort: model.effort.rawValue, jsonSchema: PracticePlan.jsonSchema
        )
        return try Self.prepared(try await client.decode(request))
    }

    private static func prepared(_ draft: PracticePlan) throws -> PracticePlan {
        var plan = draft
        var nextId = 1
        plan.topics = draft.topics.filter { !$0.questions.isEmpty }.map { topic in
            var topic = topic
            topic.questions = topic.questions.prefix(maxQuestionsPerTopic).map { question in
                defer { nextId += 1 }
                var question = question
                question.id = nextId
                return question
            }
            return topic
        }
        guard let first = plan.questions.first else { throw LLMError.emptyResponse }
        plan.openingLine = "\(draft.openingLine) \(first.question)"
        return plan
    }
}

extension PracticePlan {
    static let jsonSchema: JSONValue = [
        "type": "object",
        "properties": [
            "topics": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "title": ["type": "string"],
                        "questions": ["type": "array", "items": questionSchema],
                    ],
                    "required": ["title", "questions"],
                    "additionalProperties": false,
                ],
            ],
            "opening_line": ["type": "string"],
        ],
        "required": ["topics", "opening_line"],
        "additionalProperties": false,
    ]

    private static let questionSchema: JSONValue = [
        "type": "object",
        "properties": [
            "id": ["type": "integer"],
            "question": ["type": "string"],
            "rubric": [
                "type": "object",
                "properties": [
                    "key_points": ["type": "array", "items": ["type": "string"]],
                    "alternatives": ["type": "array", "items": ["type": "string"]],
                    "mistakes": ["type": "array", "items": ["type": "string"]],
                ],
                "required": ["key_points", "alternatives", "mistakes"],
                "additionalProperties": false,
            ],
            "card": ["type": "string"],
        ],
        "required": ["id", "question", "rubric", "card"],
        "additionalProperties": false,
    ]
}
