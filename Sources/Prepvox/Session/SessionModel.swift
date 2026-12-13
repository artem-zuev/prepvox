import Foundation
import PrepvoxCore

@Observable @MainActor
final class SessionModel {
    enum Phase: Equatable {
        case preparing
        case missing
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
            phase = .missing
            return
        }
        if let plan = interview.plan {
            phase = .ready(openingLine: plan.openingLine)
            return
        }
        guard let key = Keychain.get(Keychain.anthropicAccount), !key.isEmpty else {
            phase = .failed(String(localized: "Add your Anthropic API key in Settings"))
            return
        }
        do {
            let plan = try await PlanGenerator(client: ClaudeClient(apiKey: key))
                .makePlan(setup: interview.setup, settings: appState.settings)
            interview.plan = plan
            try appState.save(interview)
            phase = .ready(openingLine: plan.openingLine)
        } catch {
            if Task.isCancelled { return }
            phase = .failed(message(for: error))
        }
    }

    private func apiErrorMessage(status: Int, body: String) -> String {
        struct Envelope: Decodable {
            struct Detail: Decodable { let message: String }
            let error: Detail
        }
        let base = String(localized: "Claude API error (HTTP \(status))")
        guard let detail = try? JSONDecoder().decode(Envelope.self, from: Data(body.utf8)) else { return base }
        return "\(base): \(detail.error.message)"
    }

    private func message(for error: Error) -> String {
        switch error as? ClaudeError {
        case .http(401, _): String(localized: "Invalid Anthropic API key")
        case .http(let status, let body): apiErrorMessage(status: status, body: body)
        case .refusal: String(localized: "Claude declined to prepare this interview")
        case .decoding: String(localized: "Unexpected response from Claude")
        case .stream(let message): String(localized: "Claude stream error: \(message)")
        default: error.localizedDescription
        }
    }
}
