import Foundation
import PrepvoxCore

extension SessionMode {
    func choose<T>(interview: T, placement: T, lesson: T) -> T {
        switch self {
        case .interview: interview
        case .placement: placement
        case .lesson: lesson
        }
    }

    var interviewerTitle: String {
        self == .interview ? String(localized: "Interviewer") : String(localized: "Teacher")
    }
}
