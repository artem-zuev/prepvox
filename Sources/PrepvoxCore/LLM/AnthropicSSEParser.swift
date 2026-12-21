import Foundation

public enum AnthropicSSEParser {
    private static let dataPrefix = "data:"

    private struct Payload: Decodable {
        var type: String
        var delta: Delta?
        var error: StreamError?

        struct Delta: Decodable {
            var type: String?
            var text: String?
            var stopReason: String?

            enum CodingKeys: String, CodingKey {
                case type, text
                case stopReason = "stop_reason"
            }
        }

        struct StreamError: Decodable {
            var type: String?
            var message: String?
        }
    }

    public static func event(fromLine line: String) throws -> StreamEvent? {
        guard line.hasPrefix(dataPrefix) else { return nil }
        var json = line.dropFirst(dataPrefix.count)
        if json.first == " " { json = json.dropFirst() }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: Data(json.utf8)) else {
            throw LLMError.decoding(line)
        }
        return try event(from: payload)
    }

    static func event(fromJSON data: Data) throws -> StreamEvent? {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data) else {
            throw LLMError.decoding(String(decoding: data, as: UTF8.self))
        }
        return try event(from: payload)
    }

    private static func event(from payload: Payload) throws -> StreamEvent? {
        switch payload.type {
        case "content_block_delta":
            guard payload.delta?.type == "text_delta", let text = payload.delta?.text else { return nil }
            return .textDelta(text)
        case "message_delta":
            guard let reason = payload.delta?.stopReason else { return nil }
            return .stop(stopReason(reason))
        case "error":
            throw LLMError.stream("\(payload.error?.type ?? "error"): \(payload.error?.message ?? "")")
        default:
            return nil
        }
    }

    private static func stopReason(_ reason: String) -> StopReason {
        switch reason {
        case "refusal": .refused
        case "max_tokens": .truncated
        default: .finished
        }
    }
}
