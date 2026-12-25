import Foundation

enum TimePhase: Equatable, Sendable { case normal, wrapUp, timeUp }

struct TimeNote: Equatable, Sendable {
    var phase: TimePhase
    var text: String

    init(phase: TimePhase, text: String) {
        self.phase = phase
        self.text = text
    }
}

public struct InterviewClock: Sendable {
    private let plan: InterviewPlan?
    private let duration: TimeInterval
    private let mode: SessionMode

    public init(plan: InterviewPlan?, durationMinutes: Int, mode: SessionMode = .interview) {
        self.plan = plan
        self.duration = TimeInterval(durationMinutes * 60)
        self.mode = mode
    }

    func note(elapsed: TimeInterval) -> TimeNote {
        let phase = phase(at: elapsed)
        var text = "Elapsed \(Self.format(elapsed)) of \(Self.format(duration))."
        if let plan, let index = plan.blockIndex(at: elapsed) {
            text += " Current plan block: \(plan.blocks[index].title)."
        }
        switch phase {
        case .normal: break
        case .wrapUp: text += wrapUpInstruction
        case .timeUp: text += timeUpInstruction
        }
        return TimeNote(phase: phase, text: text)
    }

    private var wrapUpWindow: TimeInterval { mode == .placement ? 60 : 180 }

    private var wrapUpInstruction: String {
        switch mode {
        case .interview: " Move to your closing question."
        case .placement: " Ask one last question."
        case .lesson: " Start wrapping up: briefly recap what the student practiced today."
        case .practice: ""
        }
    }

    private var timeUpInstruction: String {
        switch mode {
        case .interview: " Time is up: thank the candidate and close the interview in one or two sentences."
        case .placement: " Time is up: thank the student, say that the results will be ready in a minute, and close in one or two sentences."
        case .lesson: " Time is up: thank the student and close the lesson in one or two sentences."
        case .practice: ""
        }
    }

    private func phase(at elapsed: TimeInterval) -> TimePhase {
        if elapsed >= duration { return .timeUp }
        if elapsed >= duration - wrapUpWindow { return .wrapUp }
        return .normal
    }

    private static func format(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
