import Foundation

public enum StreamEvent: Equatable, Sendable {
    case textDelta(String)
    case stop(reason: String?)
}

public enum ClaudeError: Error, Equatable {
    case http(status: Int, body: String)
    case stream(String)
    case refusal(String?)
    case decoding(String)
}

public enum SSEParser {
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
        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: Data(json.utf8))
        } catch {
            throw ClaudeError.decoding(line)
        }
        switch payload.type {
        case "content_block_delta":
            guard payload.delta?.type == "text_delta", let text = payload.delta?.text else { return nil }
            return .textDelta(text)
        case "message_delta":
            guard let reason = payload.delta?.stopReason else { return nil }
            return .stop(reason: reason)
        case "error":
            throw ClaudeError.stream("\(payload.error?.type ?? "error"): \(payload.error?.message ?? "")")
        default:
            return nil
        }
    }
}
