import Foundation
import os
@preconcurrency import Translation

@MainActor
final class AppleTranslator {
    private static let logger = Logger(subsystem: "io.github.artem-zuev.prepvox", category: "translation")
    private let session: TranslationSession

    init?(source: String, target: String) async {
        let source = Locale.Language(identifier: source)
        let target = Locale.Language(identifier: target)
        guard await LanguageAvailability().status(from: source, to: target) == .installed else { return nil }
        session = TranslationSession(installedSource: source, target: target)
    }

    static func status(source: String, target: String) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: Locale.Language(identifier: source), to: Locale.Language(identifier: target))
    }

    func translate(_ text: String) async -> String? {
        do {
            return try await session.translate(text).targetText
        } catch {
            Self.logger.error("Translation failed: \(String(reflecting: error), privacy: .public)")
            return nil
        }
    }
}
