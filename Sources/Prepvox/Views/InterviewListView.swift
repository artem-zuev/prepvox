import SwiftUI
import PrepvoxCore

extension InterviewSetup {
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "Untitled") : trimmed
    }
}

struct InterviewListView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow
    @State private var showingNew = false
    @State private var showingNewCourse = false
    @State private var showingNewPractice = false
    @State private var renaming: ListItem?
    @State private var newTitle = ""
    @State private var deleting: ListItem?
    @State private var failure: String?

    private var interviews: [Interview] { appState.interviews.filter { $0.mode == .interview } }
    private var practices: [Interview] { appState.interviews.filter { $0.mode == .practice } }

    var body: some View {
        @Bindable var appState = appState
        NavigationSplitView {
            Group {
                switch appState.sidebar {
                case .interviews:
                    sessionList(interviews, selection: $appState.selectedInterviewID)
                case .practice:
                    sessionList(practices, selection: $appState.selectedPracticeID)
                case .courses:
                    List(appState.courses, selection: $appState.selectedCourseID) { course in
                        CourseRow(course: course)
                            .contextMenu { itemActions(ListItem(course)) }
                    }
                    .onDeleteCommand {
                        if let course = appState.courses.first(where: { $0.id == appState.selectedCourseID }) { confirmDelete(ListItem(course)) }
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                Picker("Mode", selection: $appState.sidebar) {
                    Text("Interviews").tag(AppState.Sidebar.interviews)
                    Text("Practice").tag(AppState.Sidebar.practice)
                    Text("Courses").tag(AppState.Sidebar.courses)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 280)
            .toolbar {
                switch appState.sidebar {
                case .interviews: Button("New Interview", systemImage: "plus") { showingNew = true }
                case .practice: Button("New practice…", systemImage: "plus") { showingNewPractice = true }
                case .courses: Button("New Course", systemImage: "plus") { showingNewCourse = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button { openWindow(id: "settings") } label: {
                        Image(systemName: "gearshape")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Settings")
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
        } detail: {
            if appState.sidebar == .courses {
                courseDetail
            } else if appState.sidebar == .practice {
                practiceDetail
            } else if let interview = interviews.first(where: { $0.id == appState.selectedInterviewID }) {
                InterviewDetailView(interview: interview)
            } else if interviews.isEmpty {
                ContentUnavailableView {
                    Label("No interviews yet", systemImage: "mic.badge.plus")
                } description: {
                    Text("Create an interview from a vacancy and your resume.")
                } actions: {
                    Button("Create interview") { showingNew = true }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                ContentUnavailableView("Select an interview", systemImage: "sidebar.left")
            }
        }
        .sheet(isPresented: $showingNew) {
            NewInterviewView(settings: appState.settings) { appState.selectedInterviewID = $0.id }
        }
        .sheet(isPresented: $showingNewCourse) {
            NewCourseView(settings: appState.settings) { appState.selectedCourseID = $0.id }
        }
        .sheet(isPresented: $showingNewPractice) {
            NewPracticeView(settings: appState.settings)
        }
        .alert("Rename", isPresented: isShown($renaming), presenting: renaming) { item in
            TextField(item.placeholder, text: $newTitle)
            Button("Rename") { rename(item) }
            Button("Cancel", role: .cancel) {}
        }
        .alert(deleting.map { String(localized: "Delete “\($0.displayTitle)”?") } ?? "", isPresented: isShown($deleting), presenting: deleting) { item in
            Button("Move to Trash", role: .destructive) { delete(item) }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(item.deletionMessage)
        }
        .alert(failure ?? "", isPresented: isShown($failure)) {
            Button("OK") {}
        }
        .frame(minWidth: 960, minHeight: 620)
    }

    private func sessionList(_ sessions: [Interview], selection: Binding<UUID?>) -> some View {
        List(sessions, selection: selection) { session in
            InterviewRow(interview: session)
                .contextMenu { itemActions(ListItem(session)) }
        }
        .onDeleteCommand {
            if let session = sessions.first(where: { $0.id == selection.wrappedValue }) { confirmDelete(ListItem(session)) }
        }
    }

    @ViewBuilder
    private func itemActions(_ item: ListItem) -> some View {
        Button("Rename…") {
            newTitle = item.title
            renaming = item
        }
        Button("Delete…", role: .destructive) { confirmDelete(item) }
            .disabled(isBusy(item))
    }

    private func isBusy(_ item: ListItem) -> Bool {
        item.isCourse ? appState.isBusy(course: item.id) : appState.isBusy(item.id)
    }

    private func confirmDelete(_ item: ListItem) {
        if !isBusy(item) { deleting = item }
    }

    private func rename(_ item: ListItem) {
        do {
            if item.isCourse {
                try appState.rename(course: item.id, to: newTitle)
            } else {
                try appState.rename(interview: item.id, to: newTitle)
            }
        } catch {
            failure = String(localized: "Could not rename: \(error.localizedDescription)")
        }
    }

    private func delete(_ item: ListItem) {
        do {
            if item.isCourse {
                try appState.delete(course: item.id)
            } else {
                try appState.delete(interview: item.id)
            }
        } catch {
            failure = String(localized: "Could not move to the Trash: \(error.localizedDescription)")
        }
    }

    private func isShown<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    @ViewBuilder
    private var practiceDetail: some View {
        if let practice = practices.first(where: { $0.id == appState.selectedPracticeID }) {
            InterviewDetailView(interview: practice)
        } else if practices.isEmpty {
            ContentUnavailableView {
                Label("No practice yet", systemImage: "questionmark.bubble")
            } description: {
                Text("Answer questions on your topics by voice. The tutor corrects mistakes right away. To practice the weak topics of an interview, open its report.")
            } actions: {
                Button("New practice…") { showingNewPractice = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView("Select a practice lesson", systemImage: "sidebar.left")
        }
    }

    @ViewBuilder
    private var courseDetail: some View {
        if let course = appState.courses.first(where: { $0.id == appState.selectedCourseID }) {
            CourseView(course: course)
        } else if appState.courses.isEmpty {
            ContentUnavailableView {
                Label("No courses yet", systemImage: "graduationcap")
            } description: {
                Text("Learn a language with spoken lessons planned for your level.")
            } actions: {
                Button("Create course") { showingNewCourse = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView("Select a course", systemImage: "sidebar.left")
        }
    }
}

private struct ListItem {
    let id: UUID
    let isCourse: Bool
    let title: String
    let displayTitle: String
    let placeholder: String
    let deletionMessage: LocalizedStringKey

    init(_ interview: Interview) {
        id = interview.id
        isCourse = false
        title = interview.setup.title
        displayTitle = interview.setup.displayTitle
        placeholder = String(localized: "Untitled")
        deletionMessage = interview.mode == .practice
            ? "The lesson and its recording will be moved to the Trash."
            : "The interview and its recording will be moved to the Trash."
    }

    init(_ course: Course) {
        id = course.id
        isCourse = true
        title = course.title ?? ""
        displayTitle = course.displayTitle
        placeholder = LanguageOptions.name(course.setup.targetLanguage)
        deletionMessage = "The course, its level check and all its lessons with their recordings will be moved to the Trash."
    }
}

private struct CourseRow: View {
    let course: Course

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(course.displayTitle)
                .font(.headline)
                .lineLimit(1)
            Text(course.progressText)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(course.createdAt.formatted(date: .abbreviated, time: .omitted))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}

private struct InterviewRow: View {
    let interview: Interview

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(interview.setup.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                StatusBadge(status: interview.status)
            }
            Text("\(LanguageOptions.languages(of: interview.setup)) · \(interview.setup.durationMinutes) min")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(interview.createdAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}

private struct InterviewDetailView: View {
    let interview: Interview
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                if let practice = interview.practice {
                    PracticeResultsView(practice: practice, started: interview.status != .draft)
                    ReportView(interview: interview)
                    if interview.report == nil, !interview.turns.isEmpty { TranscriptCard(interview: interview) }
                } else {
                    ReportView(interview: interview)
                    TextCard(title: "Vacancy", systemImage: "briefcase", text: interview.setup.vacancy)
                    TextCard(title: "Resume", systemImage: "person.text.rectangle", text: interview.setup.resume)
                }
            }
            .frame(maxWidth: 820)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private var header: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(interview.setup.displayTitle)
                    .font(.title.bold())
                HStack(spacing: 14) {
                    Chip(systemImage: "globe", tint: .blue, text: LanguageOptions.languages(of: interview.setup))
                    Chip(systemImage: "clock", tint: .orange, text: "\(interview.setup.durationMinutes) min")
                    StatusBadge(status: interview.status)
                }
                Text(interview.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                statusAction
            }
        }
    }

    @ViewBuilder
    private var statusAction: some View {
        switch interview.status {
        case .draft:
            openButton(interview.mode == .practice ? "Start lesson" : "Start interview")
        case .inProgress:
            openButton(interview.mode == .practice ? "Open lesson" : "Open interview")
        case .interrupted:
            Label(interview.mode == .practice
                  ? "This lesson was interrupted. Results and feedback cover the recorded part."
                  : "This interview was interrupted. Feedback covers the recorded part.", systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.orange)
            reportAction
        case .finished:
            Label("Finished", systemImage: "checkmark.seal")
                .foregroundStyle(.green)
            reportAction
        }
    }

    @ViewBuilder
    private var reportAction: some View {
        if interview.report == nil {
            switch appState.reportStatus[interview.id] {
            case .generating:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(interview.mode == .practice ? "Reviewing your lesson…" : "Analyzing your interview…").foregroundStyle(.secondary)
                }
            case .failed(let message):
                HStack(spacing: 12) {
                    Text(message).foregroundStyle(.red)
                    Button("Try again") { appState.generateReport(for: interview.id) }
                }
            case nil where interview.hasAnswers:
                Button { appState.generateReport(for: interview.id) } label: {
                    Label("Get feedback", systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            case nil:
                Text("No answers were recorded, so there is nothing to review.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func openButton(_ title: LocalizedStringKey) -> some View {
        Button { openWindow(id: "session", value: interview.id) } label: {
            Label(title, systemImage: "play.fill")
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}

private struct TextCard: View {
    let title: LocalizedStringKey
    let systemImage: String
    let text: String
    @State private var expanded = false

    private var isLong: Bool { text.count > 600 }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Label(title, systemImage: systemImage)
                    .font(.headline)
                Text(text)
                    .font(.body)
                    .lineSpacing(3)
                    .lineLimit(isLong && !expanded ? 12 : nil)
                    .textSelection(.enabled)
                if isLong {
                    Button(expanded ? "Show less" : "Show more") { expanded.toggle() }
                        .buttonStyle(.link)
                }
            }
        }
    }
}
