import Foundation
import PrepvoxCore

extension AppState {
    func loadExplanations(for id: UUID) throws {
        guard explanations[id] == nil else { return }
        explanations[id] = try storage.loadExplanations(interviewId: id).map { ExplanationEntry(question: $0.question, state: .ready($0.answer)) }
    }

    func isExplaining(_ id: UUID) -> Bool {
        explanations[id]?.contains { $0.state == .writing } ?? false
    }

    func canAsk(about id: UUID) -> Bool {
        explanations[id] != nil && !isWritingStudyGuide(id)
    }

    func ask(_ question: StudyGuideQuestion, interview id: UUID) {
        guard canAsk(about: id), var entries = explanations[id] else { return }
        entries.insert(ExplanationEntry(question: question, state: .writing), at: question.position(in: entries.map(\.question)))
        explanations[id] = entries
        answer(question, interview: id)
    }

    func retryExplanation(_ questionId: UUID, interview id: UUID) {
        guard canAsk(about: id), let index = explanations[id]?.firstIndex(where: { $0.id == questionId }),
              var entry = explanations[id]?[index], case .failed = entry.state else { return }
        entry.question.askedAt = Date()
        entry.state = .writing
        explanations[id]?[index] = entry
        answer(entry.question, interview: id)
    }

    func removeExplanation(_ questionId: UUID, interview id: UUID) throws {
        guard var entries = explanations[id], let index = entries.firstIndex(where: { $0.id == questionId }),
              entries[index].state != .writing else { return }
        let removed = entries.remove(at: index)
        if removed.explanation != nil { try storage.saveExplanations(entries.compactMap(\.explanation), interviewId: id) }
        explanations[id] = entries
    }

    private func answer(_ question: StudyGuideQuestion, interview id: UUID) {
        let model = settings.backgroundModel
        Task {
            do {
                let client = try llmClient(for: .background)
                guard let interview = interviews.first(where: { $0.id == id }), let guide = storage.loadStudyGuide(interviewId: id) else {
                    throw CocoaError(.fileReadNoSuchFile)
                }
                let explanation = try await ExplanationGenerator(client: client).explain(
                    question, guide: guide, explanations: explanations[id]?.compactMap(\.explanation) ?? [], setup: interview.setup, model: model)
                try finish(explanation, interview: id)
            } catch {
                guard let index = explanations[id]?.firstIndex(where: { $0.id == question.id }) else { return }
                explanations[id]?[index].state = .failed(LLMErrorMessage.text(for: error, provider: model.provider))
            }
        }
    }

    private func finish(_ explanation: StudyGuideExplanation, interview id: UUID) throws {
        guard var entries = explanations[id], let index = entries.firstIndex(where: { $0.id == explanation.question.id }) else { return }
        entries[index].state = .ready(explanation.answer)
        try storage.saveExplanations(entries.compactMap(\.explanation), interviewId: id)
        explanations[id] = entries
    }
}
