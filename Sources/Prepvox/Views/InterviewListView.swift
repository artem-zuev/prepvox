import SwiftUI
import PrepvoxCore

extension InterviewSetup {
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }
}

private extension InterviewStatus {
    var label: String {
        switch self {
        case .draft: "Draft"
        case .inProgress: "In progress"
        case .interrupted: "Interrupted"
        case .finished: "Finished"
        }
    }
}

struct InterviewListView: View {
    @Environment(AppState.self) private var appState
    @State private var selection: UUID?
    @State private var showingNew = false

    var body: some View {
        NavigationSplitView {
            List(appState.interviews, selection: $selection) { interview in
                VStack(alignment: .leading) {
                    Text(interview.setup.displayTitle)
                    HStack {
                        Text(interview.createdAt.formatted(date: .abbreviated, time: .shortened))
                        Spacer()
                        Text(interview.status.label)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            if let interview = appState.interviews.first(where: { $0.id == selection }) {
                InterviewDetailView(interview: interview)
            } else {
                ContentUnavailableView("No interview selected", systemImage: "mic")
            }
        }
        .toolbar {
            Button("New Interview", systemImage: "plus") { showingNew = true }
        }
        .sheet(isPresented: $showingNew) {
            NewInterviewView(settings: appState.settings) { selection = $0.id }
        }
        .frame(minWidth: 800, minHeight: 500)
    }
}

private struct InterviewDetailView: View {
    let interview: Interview
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(interview.setup.displayTitle)
                    .font(.title)
                Text("\(LanguageOptions.name(interview.setup.interviewLanguage)) → \(LanguageOptions.name(interview.setup.nativeLanguage)), \(interview.setup.durationMinutes) min")
                if interview.status == .interrupted {
                    Label("Interrupted", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                } else {
                    Text(interview.status.label).foregroundStyle(.secondary)
                }
                if interview.status == .draft {
                    Button("Start") { openWindow(id: "session", value: interview.id) }
                }
                textSection("Vacancy", interview.setup.vacancy)
                textSection("Resume", interview.setup.resume)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func textSection(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 6))
        }
    }
}
