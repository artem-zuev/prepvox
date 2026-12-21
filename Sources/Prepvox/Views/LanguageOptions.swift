import Foundation
import PrepvoxCore

enum LanguageOptions {
    static let interview = ["en-US", "en-GB", "de-DE", "fr-FR", "es-ES", "it-IT", "pt-BR"]
    static let native = ["ru", "uk", "en", "de", "fr", "es"]

    static func name(_ id: String) -> String {
        Locale.current.localizedString(forIdentifier: id) ?? id
    }
}
