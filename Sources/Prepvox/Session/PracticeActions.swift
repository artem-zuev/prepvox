import Foundation
import PrepvoxCore

extension AppState {
    func createPractice(_ setup: InterviewSetup, source: PracticeSource, material: String?) throws -> Interview {
        let session = Interview(id: UUID(), createdAt: Date(), setup: setup, status: .draft, plan: nil, turns: [], report: nil,
                                practice: Practice(source: source))
        if let material { try storage.savePracticeMaterial(material, interviewId: session.id) }
        try save(session)
        return session
    }

    func makePracticePlan(for session: Interview, practice: Practice, client: any LLMClient) async throws -> PracticePlan {
        let material: String? = switch practice.source {
        case .studyGuide: try storage.loadPracticeMaterial(interviewId: session.id)
        case .ownTopics: nil
        }
        return try await PracticeGenerator(client: client, model: settings.backgroundModel)
            .makePlan(setup: session.setup, source: practice.source, material: material)
    }

    func studyGuideSections(of id: UUID) throws -> [StudyGuideDocument.Section] {
        guard let guide = storage.loadStudyGuide(interviewId: id) else { throw CocoaError(.fileReadNoSuchFile) }
        let explained = StudyGuideDocument(guide).markdown(with: try storage.loadExplanations(interviewId: id))
        return StudyGuideDocument(explained).sections
    }
}
