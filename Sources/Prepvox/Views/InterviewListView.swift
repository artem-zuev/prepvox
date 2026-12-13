import SwiftUI
import PrepvoxCore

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
                    Text(interview.setup.title.isEmpty ? "Untitled" : interview.setup.title)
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
            NewInterviewView { selection = $0.id }
        }
        .frame(minWidth: 800, minHeight: 500)
    }
}

private struct InterviewDetailView: View {
    let interview: Interview

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(interview.setup.title.isEmpty ? "Untitled" : interview.setup.title)
                    .font(.title)
                Text("\(LanguageOptions.name(interview.setup.interviewLanguage)) → \(LanguageOptions.name(interview.setup.nativeLanguage)), \(interview.setup.durationMinutes) min")
                Text(interview.status.label).foregroundStyle(.secondary)
                if interview.status == .interrupted {
                    Label("Interrupted", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                if interview.status == .draft {
                    Button("Start") {}
                        .disabled(true)
                        .help("Available in the next stage")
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
            ScrollView {
                Text(text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 160)
            .padding(8)
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 6))
        }
    }
}
