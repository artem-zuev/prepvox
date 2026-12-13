import Foundation

public struct Message: Codable, Equatable, Sendable {
    public enum Role: String, Codable, Sendable { case user, assistant, system }
    public var role: Role
    public var content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

public enum JSONValue: Encodable, Equatable, Sendable,
    ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
    ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

public struct MessageRequest: Encodable, Sendable {
    public var model: String
    public var maxTokens: Int
    public var system: String?
    public var messages: [Message]
    public var effort: String?
    public var jsonSchema: JSONValue?
    public var thinkingBetweenTools: Bool
    public var stream: Bool

    public init(model: String, maxTokens: Int, system: String? = nil, messages: [Message],
                effort: String? = nil, jsonSchema: JSONValue? = nil,
                thinkingBetweenTools: Bool = false, stream: Bool = false) {
        self.model = model
        self.maxTokens = maxTokens
        self.system = system
        self.messages = messages
        self.effort = effort
        self.jsonSchema = jsonSchema
        self.thinkingBetweenTools = thinkingBetweenTools
        self.stream = stream
    }

    private enum CodingKeys: String, CodingKey {
        case model, system, messages, thinking, fallbacks, stream
        case maxTokens = "max_tokens"
        case outputConfig = "output_config"
        case cacheControl = "cache_control"
    }

    private struct OutputConfig: Encodable {
        var effort: String?
        var format: Format?

        struct Format: Encodable {
            var type = "json_schema"
            var schema: JSONValue
        }
    }

    private struct TypeTag: Encodable {
        var type: String
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(model, forKey: .model)
        try container.encode(maxTokens, forKey: .maxTokens)
        try container.encodeIfPresent(system, forKey: .system)
        try container.encode(messages, forKey: .messages)
        if effort != nil || jsonSchema != nil {
            let config = OutputConfig(effort: effort, format: jsonSchema.map { OutputConfig.Format(schema: $0) })
            try container.encode(config, forKey: .outputConfig)
        }
        if thinkingBetweenTools && model.hasPrefix("claude-sonnet-5-5") {
            try container.encode(TypeTag(type: "between_tools"), forKey: .thinking)
        }
        try container.encode(TypeTag(type: "ephemeral"), forKey: .cacheControl)
        if !model.hasPrefix("claude-haiku") {
            try container.encode("default", forKey: .fallbacks)
        }
        try container.encode(stream, forKey: .stream)
    }
}
