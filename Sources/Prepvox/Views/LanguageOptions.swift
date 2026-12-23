import Foundation
import PrepvoxCore

enum LanguageOptions {
    static let interview = AppSettings.interviewLanguages
    static let course = AppSettings.courseLanguages
    static let native = AppSettings.nativeLanguages
    private static let interfaceLocale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")

    static func name(_ id: String) -> String {
        interfaceLocale.localizedString(forIdentifier: id) ?? id
    }

    static func languages(of setup: InterviewSetup) -> String {
        setup.isInNativeLanguage ? name(setup.interviewLanguage) : "\(name(setup.interviewLanguage)) → \(name(setup.nativeLanguage))"
    }
}
