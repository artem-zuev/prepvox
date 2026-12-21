import Foundation
import PrepvoxCore

enum LanguageOptions {
    static let interview = ["en-US", "en-GB", "de-DE", "fr-FR", "es-ES", "it-IT", "pt-BR"]
    static let native = AppSettings.nativeLanguages
    private static let interfaceLocale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")

    static func name(_ id: String) -> String {
        interfaceLocale.localizedString(forIdentifier: id) ?? id
    }
}
