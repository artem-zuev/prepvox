import Foundation
@preconcurrency import Translation

@MainActor
final class AppleTranslator {
    private let session: TranslationSession

    init?(source: String, target: String) async {
        let source = Locale.Language(identifier: source)
        let target = Locale.Language(identifier: target)
        guard #available(macOS 26.4, *),
              await LanguageAvailability().status(from: source, to: target) == .installed else { return nil }
        session = TranslationSession(installedSource: source, target: target, preferredStrategy: .lowLatency)
    }

    static func status(source: String, target: String) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
    }

    func translate(_ text: String) async -> String? {
        try? await session.translate(text).targetText
    }
}
