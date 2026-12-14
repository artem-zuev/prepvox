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
    @State private var showingNew = false

    var body: some View {
        @Bindable var appState = appState
        NavigationSplitView {
            List(appState.interviews, selection: $appState.selectedInterviewID) { interview in
                InterviewRow(interview: interview)
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 280)
            .toolbar {
                Button("New Interview", systemImage: "plus") { showingNew = true }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    SettingsLink {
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
            if let interview = appState.interviews.first(where: { $0.id == appState.selectedInterviewID }) {
                InterviewDetailView(interview: interview)
            } else if appState.interviews.isEmpty {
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
        .frame(minWidth: 960, minHeight: 620)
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
            Text("\(LanguageOptions.name(interview.setup.interviewLanguage)) → \(LanguageOptions.name(interview.setup.nativeLanguage)) · \(interview.setup.durationMinutes) min")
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
                ReportView(interview: interview)
                TextCard(title: "Vacancy", systemImage: "briefcase", text: interview.setup.vacancy)
                TextCard(title: "Resume", systemImage: "person.text.rectangle", text: interview.setup.resume)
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
                    chip(systemImage: "globe", tint: .blue, text: "\(LanguageOptions.name(interview.setup.interviewLanguage)) → \(LanguageOptions.name(interview.setup.nativeLanguage))")
                    chip(systemImage: "clock", tint: .orange, text: "\(interview.setup.durationMinutes) min")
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
            openButton("Start interview")
        case .inProgress:
            openButton("Open interview")
        case .interrupted:
            Label("This interview was interrupted. Feedback covers the recorded part.", systemImage: "exclamationmark.triangle")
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
                    Text("Analyzing your interview…").foregroundStyle(.secondary)
                }
            case .failed(let message):
                HStack(spacing: 12) {
                    Text(message).foregroundStyle(.red)
                    Button("Try again") { appState.generateReport(for: interview.id) }
                }
            case nil where interview.turns.contains { $0.speaker == .candidate && !$0.text.isEmpty }:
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

    private func chip(systemImage: String, tint: Color, text: String) -> some View {
        HStack(spacing: 6) {
            IconTile(systemImage: systemImage, tint: tint, size: 22)
            Text(text)
        }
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
