import Foundation
import PrepvoxCore

extension CEFRLevel {
    var title: String {
        self == .belowA2 ? String(localized: "Below A2") : rawValue
    }
}
