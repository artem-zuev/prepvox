import PrepvoxCore

enum LLMRole {
    case background, live
}

extension AppSettings {
    func model(for role: LLMRole) -> ModelChoice {
        role == .background ? backgroundModel : liveModel
    }
}
