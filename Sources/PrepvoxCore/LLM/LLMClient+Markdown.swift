import Foundation

extension LLMClient {
    func markdown(_ request: MessageRequest, onDelta: (String) async -> Void = { _ in }) async throws -> String {
        var text = ""
        var finished = false
        for try await event in stream(request) {
            switch event {
            case .textDelta(let delta):
                text += delta
                await onDelta(delta)
            case .stop(let reason):
                try reason.requireFinished()
                finished = true
            }
        }
        guard finished else { throw LLMError.incomplete }
        guard text.contains(where: { !$0.isWhitespace }) else { throw LLMError.emptyResponse }
        return text.trimmingCharacters(in: .newlines) + "\n"
    }
}
