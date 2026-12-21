import Foundation
import Testing
@testable import PrepvoxCore

func collect<Element>(_ stream: AsyncThrowingStream<Element, Error>) async -> ([Element], Error?) {
    var elements: [Element] = []
    do {
        for try await element in stream { elements.append(element) }
        return (elements, nil)
    } catch {
        return (elements, error)
    }
}

func reply(_ status: Int, _ body: String, url: URL, headers: [String: String] = [:]) -> (HTTPURLResponse, Data) {
    (HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)!, Data(body.utf8))
}

func jsonObject(_ data: Data?) throws -> [String: Any] {
    let data = try #require(data)
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

func anthropicStream(_ deltas: [String], stopReason: String = "end_turn") throws -> String {
    func event(_ payload: [String: Any]) throws -> String {
        "event: x\ndata: " + String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self) + "\n\n"
    }
    return try event(["type": "message_start", "message": [String: Any]()])
        + deltas.map { try event(["type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": $0]]) }.joined()
        + event(["type": "message_delta", "delta": ["stop_reason": stopReason]])
        + event(["type": "message_stop"])
}

func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
}

func schemaText(_ schema: JSONValue) throws -> String {
    String(decoding: try JSONEncoder().encode(schema), as: UTF8.self)
}
