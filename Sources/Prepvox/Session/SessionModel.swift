import Foundation
import PrepvoxCore

@Observable @MainActor
final class SessionModel {
    enum Phase: Equatable {
        case preparing
        case ready(openingLine: String)
        case failed(String)
    }

    private(set) var phase: Phase = .preparing
    private let interviewId: UUID
    private let appState: AppState

    init(interviewId: UUID, appState: AppState) {
        self.interviewId = interviewId
        self.appState = appState
    }

    func prepare() async {
        phase = .preparing
        guard var interview = appState.interviews.first(where: { $0.id == interviewId }) else {
            phase = .failed("Interview not found")
            return
        }
        if let plan = interview.plan {
            phase = .ready(openingLine: plan.openingLine)
            return
        }
        guard let key = Keychain.get("anthropic"), !key.isEmpty else {
            phase = .failed("Add your Anthropic API key in Settings")
            return
        }
        do {
            let plan = try await PlanGenerator(client: ClaudeClient(apiKey: key))
                .makePlan(setup: interview.setup, settings: appState.settings)
            interview.plan = plan
            try appState.save(interview)
            phase = .ready(openingLine: plan.openingLine)
        } catch {
            phase = .failed(message(for: error))
        }
    }

    private func message(for error: Error) -> String {
        switch error as? ClaudeError {
        case .http(401, _): "Invalid Anthropic API key"
        case .http(let status, _): "Claude API error (HTTP \(status))"
        case .refusal: "Claude declined to prepare this interview"
        case .decoding: "Unexpected response from Claude"
        case .stream(let message): "Claude stream error: \(message)"
        default: error.localizedDescription
        }
    }
}
