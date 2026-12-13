import Foundation

public enum TimePhase: Equatable, Sendable { case normal, wrapUp, timeUp }

public struct TimeNote: Equatable, Sendable {
    public var phase: TimePhase
    public var text: String

    public init(phase: TimePhase, text: String) {
        self.phase = phase
        self.text = text
    }
}

public struct InterviewClock: Sendable {
    private static let wrapUpWindow: TimeInterval = 180

    private let plan: InterviewPlan
    private let duration: TimeInterval

    public init(plan: InterviewPlan, durationMinutes: Int) {
        self.plan = plan
        self.duration = TimeInterval(durationMinutes * 60)
    }

    public func note(elapsed: TimeInterval) -> TimeNote {
        let phase = phase(at: elapsed)
        var text = "Elapsed \(Self.format(elapsed)) of \(Self.format(duration))."
        if let block = block(at: elapsed) {
            text += " Current plan block: \(block.title)."
        }
        switch phase {
        case .normal: break
        case .wrapUp: text += " Move to your closing question."
        case .timeUp: text += " Time is up: thank the candidate and close the interview in one or two sentences."
        }
        return TimeNote(phase: phase, text: text)
    }

    private func phase(at elapsed: TimeInterval) -> TimePhase {
        if elapsed >= duration { return .timeUp }
        if elapsed >= duration - Self.wrapUpWindow { return .wrapUp }
        return .normal
    }

    private func block(at elapsed: TimeInterval) -> PlanBlock? {
        var end: TimeInterval = 0
        for block in plan.blocks {
            end += TimeInterval(block.minutes * 60)
            if end > elapsed { return block }
        }
        return plan.blocks.last
    }

    private static func format(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
