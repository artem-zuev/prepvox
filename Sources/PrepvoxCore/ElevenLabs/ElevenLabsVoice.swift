import Foundation

public struct ElevenLabsVoice: Identifiable, Hashable, Sendable {
    public struct Preview: Hashable, Sendable {
        public let url: URL
        public let language: String?
    }

    public let id: String
    public let name: String
    public let traits: String
    public let persona: VoicePersona?
    public let previews: [Preview]

    public func preview(for language: String) -> Preview? {
        let wanted = Self.tag(language)
        return previews.first { $0.language.map(Self.tag) == wanted }
            ?? previews.first { $0.language.map(Self.baseTag) == Self.baseTag(wanted) }
            ?? previews.first { $0.language == nil }
    }

    private static func tag(_ code: String) -> String {
        code.replacingOccurrences(of: "_", with: "-").lowercased()
    }

    private static func baseTag(_ code: String) -> String {
        String(tag(code).prefix { $0 != "-" })
    }
}
