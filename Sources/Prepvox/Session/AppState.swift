import Foundation
import PrepvoxCore

@Observable @MainActor
final class AppState {
    let storage: Storage
    var settings: AppSettings {
        didSet {
            try? storage.saveSettings(settings)
            if settings.appLanguage != oldValue.appLanguage { Self.apply(settings.appLanguage) }
        }
    }
    var interviews: [Interview] = []
    var courses: [Course] = []
    var activeSessionID: UUID?
    var sidebar = Sidebar.interviews
    var selectedInterviewID: UUID?
    var selectedCourseID: UUID?
    var selectedPracticeID: UUID?
    var reportStatus: [UUID: ReportStatus] = [:]
    var studyGuideStatus: [UUID: StudyGuideStatus] = [:]
    var explanations: [UUID: [ExplanationEntry]] = [:]

    enum Sidebar: Hashable {
        case interviews, courses, practice
    }

    enum ReportStatus: Equatable {
        case generating
        case failed(String)
    }

    enum StudyGuideStatus: Equatable {
        case writing(words: Int)
        case failed(String)
    }

    init(storage: Storage) {
        self.storage = storage
        self.settings = storage.loadSettings()
        reload()
    }

    private static func apply(_ language: AppLanguage) {
        if let identifier = language.localeIdentifier {
            UserDefaults.standard.set([identifier], forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        }
    }

    func reload() {
        interviews = (try? storage.list()) ?? []
        courses = (try? storage.listCourses()) ?? []
    }

    func create(_ setup: InterviewSetup) throws -> Interview {
        let interview = Interview(id: UUID(), createdAt: Date(), setup: setup, status: .draft, plan: nil, turns: [], report: nil)
        try save(interview)
        return interview
    }

    func generateReport(for id: UUID) {
        guard reportStatus[id] != .generating,
              let interview = interviews.first(where: { $0.id == id }), interview.isReviewable else { return }
        let settings = settings
        let client: any LLMClient
        do {
            client = try llmClient(for: .background)
        } catch {
            reportStatus[id] = .failed(LLMErrorMessage.text(for: error, provider: settings.backgroundModel.provider))
            return
        }
        reportStatus[id] = .generating
        Task {
            do {
                let generator = CourseGenerator(client: client, model: settings.backgroundModel)
                switch interview.mode {
                case .interview, .practice:
                    let report = try await FeedbackGenerator(client: client).makeReport(interview: interview, settings: settings)
                    try update(interview: id) { $0.report = report }
                case .placement:
                    try await assessPlacement(interview, generator: generator)
                case .lesson:
                    try await reviewLesson(interview, generator: generator)
                }
                reportStatus[id] = nil
            } catch {
                reportStatus[id] = .failed(LLMErrorMessage.text(for: error, provider: settings.backgroundModel.provider))
            }
        }
    }

    func writeStudyGuide(for id: UUID) {
        guard !isWritingStudyGuide(id), !isExplaining(id),
              let interview = interviews.first(where: { $0.id == id }), interview.mode == .interview,
              let report = interview.report else { return }
        let settings = settings
        let client: any LLMClient
        do {
            client = try llmClient(for: .background)
        } catch {
            studyGuideStatus[id] = .failed(LLMErrorMessage.text(for: error, provider: settings.backgroundModel.provider))
            return
        }
        studyGuideStatus[id] = .writing(words: 0)
        Task {
            do {
                let guide = try await StudyGuideGenerator(client: client).write(interview: interview, report: report, settings: settings) { words in
                    await self.showStudyGuideProgress(words, for: id)
                }
                try storage.saveStudyGuide(guide, interviewId: id)
                explanations[id] = []
                studyGuideStatus[id] = nil
            } catch {
                studyGuideStatus[id] = .failed(LLMErrorMessage.text(for: error, provider: settings.backgroundModel.provider))
            }
        }
    }

    private func showStudyGuideProgress(_ words: Int, for id: UUID) {
        let shown = words / 10 * 10
        guard case .writing(let current) = studyGuideStatus[id], current != shown else { return }
        studyGuideStatus[id] = .writing(words: shown)
    }

    func isWritingStudyGuide(_ id: UUID) -> Bool {
        if case .writing = studyGuideStatus[id] { true } else { false }
    }

    func hasStudyGuide(_ id: UUID) -> Bool {
        FileManager.default.fileExists(atPath: storage.studyGuideURL(interviewId: id).path)
    }

    func save(_ interview: Interview) throws {
        try storage.save(interview)
        if let index = interviews.firstIndex(where: { $0.id == interview.id }) {
            interviews[index] = interview
        } else {
            interviews.insert(interview, at: 0)
        }
    }

    @discardableResult
    func update(interview id: UUID, _ change: (inout Interview) -> Void) throws -> Interview? {
        guard var interview = interviews.first(where: { $0.id == id }) else { return nil }
        change(&interview)
        try save(interview)
        return interview
    }

    func isBusy(_ id: UUID) -> Bool {
        activeSessionID == id || reportStatus[id] == .generating || isWritingStudyGuide(id) || isExplaining(id)
    }

    func rename(interview id: UUID, to title: String) throws {
        try update(interview: id) { $0.setup.title = title }
    }

    func delete(interview id: UUID) throws {
        guard !isBusy(id) else { return }
        do {
            try storage.delete(id: id)
        } catch {
            reload()
            throw error
        }
        interviews.removeAll { $0.id == id }
        reportStatus[id] = nil
        studyGuideStatus[id] = nil
        explanations[id] = nil
        if selectedInterviewID == id { selectedInterviewID = nil }
        if selectedPracticeID == id { selectedPracticeID = nil }
    }
}
