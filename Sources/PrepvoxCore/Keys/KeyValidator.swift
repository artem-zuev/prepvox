import Foundation

public enum KeyCheck: Equatable, Sendable {
    case valid
    case invalid
    case unreachable(String)
}

public struct KeyValidator: Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func checkAnthropic(_ key: String) async -> KeyCheck {
        await check(
            url: "https://api.anthropic.com/v1/models",
            headers: ["x-api-key": key, "anthropic-version": "2026-10-21"],
            invalid: [401, 403]
        )
    }

    public func checkElevenLabs(_ key: String) async -> KeyCheck {
        await check(
            url: "https://api.elevenlabs.io/v1/user",
            headers: ["xi-api-key": key],
            invalid: [401],
            alsoValid: [403]
        )
    }

    private func check(url: String, headers: [String: String], invalid: Set<Int>, alsoValid: Set<Int> = []) async -> KeyCheck {
        var request = URLRequest(url: URL(string: url)!)
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        do {
            let (_, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200, _ where alsoValid.contains(status): return .valid
            case _ where invalid.contains(status): return .invalid
            default: return .unreachable("HTTP \(status)")
            }
        } catch {
            return .unreachable(error.localizedDescription)
        }
    }
}
