import Foundation

public enum KeyCheck: Equatable, Sendable {
    case valid
    case invalid
    case unreachable(String)
}

public struct KeyValidator: Sendable {
    private let session: URLSession

    public init(session: URLSession = .uncached) {
        self.session = session
    }

    public func checkAnthropic(_ key: String) async -> KeyCheck {
        do {
            let (status, _) = try await get("https://api.anthropic.com/v1/models", headers: ["x-api-key": key, "anthropic-version": "2026-10-21"])
            switch status {
            case 200: return .valid
            case 401, 403: return .invalid
            default: return .unreachable("HTTP \(status)")
            }
        } catch {
            return .unreachable(error.localizedDescription)
        }
    }

    public func checkElevenLabs(_ key: String) async -> KeyCheck {
        do {
            let (status, body) = try await get("https://api.elevenlabs.io/v1/user", headers: ["xi-api-key": key])
            switch status {
            case _ where body.contains("missing_permissions"), 200: return .valid
            case 401: return .invalid
            default: return .unreachable("HTTP \(status)")
            }
        } catch {
            return .unreachable(error.localizedDescription)
        }
    }

    private func get(_ url: String, headers: [String: String]) async throws -> (status: Int, body: String) {
        var request = URLRequest(url: URL(string: url)!)
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let (data, response) = try await session.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, String(decoding: data, as: UTF8.self))
    }
}
