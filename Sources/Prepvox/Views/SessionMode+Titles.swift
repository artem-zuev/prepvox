import Foundation
import PrepvoxCore

extension SessionMode {
    func choose<T>(interview: T, placement: T, lesson: T, practice: T? = nil) -> T {
        switch self {
        case .interview: interview
        case .placement: placement
        case .lesson: lesson
        case .practice: practice ?? lesson
        }
    }

    var interviewerTitle: String {
        switch self {
        case .interview: String(localized: "Interviewer")
        case .placement, .lesson: String(localized: "Teacher")
        case .practice: String(localized: "Tutor")
        }
    }
}
