import SwiftUI
import AppKit
import UniformTypeIdentifiers
import WebKit
import PrepvoxCore

struct StudyGuideActions: View {
    let interviewId: UUID
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow
    @State private var confirmingRewrite = false
    @State private var choosingPractice = false

    var body: some View {
        let exists = appState.hasStudyGuide(interviewId)
        HStack(spacing: 12) {
            if exists {
                Button { openWindow(id: "study-guide", value: interviewId) } label: {
                    Label("Open study guide", systemImage: "book")
                }
                .buttonStyle(.borderedProminent)
            }
            Button { choosingPractice = true } label: {
                Label("Practice weak topics", systemImage: "questionmark.bubble")
            }
            .disabled(!exists || appState.isWritingStudyGuide(interviewId))
            .help(exists ? "Answer questions on the topics of the study guide by voice" : "Available once the study guide is written")
            switch appState.studyGuideStatus[interviewId] {
            case .writing(let words):
                ProgressView().controlSize(.small)
                Group {
                    if words > 0 { Text("Writing the study guide… \(words) words") } else { Text("Writing the study guide…") }
                }
                .foregroundStyle(.secondary)
            case .failed(let message):
                Text(message).foregroundStyle(.red)
                Button("Try again") {
                    if explanationCount == 0 { appState.writeStudyGuide(for: interviewId) } else { confirmingRewrite = true }
                }
                .disabled(appState.isExplaining(interviewId))
            case nil where exists:
                Button("Write again…") { confirmingRewrite = true }
                    .disabled(appState.isExplaining(interviewId))
            case nil:
                Button { appState.writeStudyGuide(for: interviewId) } label: {
                    Label("Study weak topics", systemImage: "book.pages")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .confirmationDialog("Write the study guide again?", isPresented: $confirmingRewrite) {
            Button("Write again") { appState.writeStudyGuide(for: interviewId) }
            Button("Cancel", role: .cancel) {}
        } message: {
            switch explanationCount {
            case 0: Text("The new study guide replaces the current one once it is written. Until then the current one stays open to read.")
            case let count?: Text("The new study guide replaces the current one once it is written. Explanations that will be deleted with the current one: \(count). To keep them, export the current study guide first.")
            case nil: Text("The new study guide replaces the current one once it is written. The explanations in the current one could not be read and will be deleted with it.")
            }
        }
        .sheet(isPresented: $choosingPractice) {
            if let interview = appState.interviews.first(where: { $0.id == interviewId }) {
                NewPracticeView(settings: appState.settings, interview: interview)
            }
        }
        .onAppear { try? appState.loadExplanations(for: interviewId) }
    }

    private var explanationCount: Int? {
        appState.explanations[interviewId]?.count { $0.explanation != nil }
    }
}

struct StudyGuideView: View {
    let interviewId: UUID
    @Environment(AppState.self) private var appState
    @State private var page = StudyGuidePage()
    @State private var markdown: String?
    @State private var asking: StudyGuideSelection?
    @State private var prompt = ""
    @State private var deleting: UUID?
    @State private var unreadableExplanations: String?
    @State private var failure: String?

    private var interview: Interview? { appState.interviews.first { $0.id == interviewId } }
    private var entries: [ExplanationEntry] { appState.explanations[interviewId] ?? [] }

    var body: some View {
        Group {
            if let interview, let markdown {
                VStack(spacing: 0) {
                    WebView(page.web)
                        .overlay { askButton }
                        .clipped()
                        .onAppear { page.onAction = perform }
                        .onDisappear { page.onAction = { _, _ in } }
                    Divider()
                    footer
                }
                .toolbar {
                    Button("Export Markdown…", systemImage: "square.and.arrow.up") { export(markdown, title: interview.setup.displayTitle) }
                }
                .navigationTitle(interview.setup.displayTitle)
                .navigationSubtitle("Study guide")
            } else {
                ContentUnavailableView("No study guide", systemImage: "book.closed")
            }
        }
        .frame(minWidth: 560, minHeight: 480)
        .task(id: appState.studyGuideStatus[interviewId] == nil) {
            loadExplanations()
            let latest = appState.storage.loadStudyGuide(interviewId: interviewId)
            guard latest != markdown else { return }
            markdown = latest
            asking = nil
            if let latest { await page.load(StudyGuideDocument(latest)) }
        }
        .task(id: page.isLoaded ? entries : nil) {
            if page.isLoaded { await page.show(entries) }
        }
        .confirmationDialog("Delete this explanation?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { id in
            Button("Delete", role: .destructive) { remove(id) }
            Button("Cancel", role: .cancel) {}
        }
        .alert(failure ?? "", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") {}
        }
    }

    @ViewBuilder private var footer: some View {
        Group {
            if let unreadableExplanations {
                Label("Could not read the saved explanations, so new questions are off: \(unreadableExplanations)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            } else {
                Label("Written by a model. Check the details against the official documentation.", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var askButton: some View {
        if let place = page.selection ?? asking, appState.canAsk(about: interviewId) {
            GeometryReader { geometry in
                if (0...geometry.size.height).contains(place.end.y) {
                    Button("Ask about the selection", systemImage: "questionmark.bubble") { asking = place }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut("e")
                        .help("Ask about the selection (⌘E)")
                        .popover(isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } })) {
                            if let asking {
                                ExplanationPrompt(selection: asking, prompt: $prompt) { ask($0, about: asking) }
                            }
                        }
                        .position(x: min(place.end.x + 20, geometry.size.width - 24), y: min(place.end.y + 16, geometry.size.height - 16))
                }
            }
        }
    }

    private func ask(_ prompt: String, about selection: StudyGuideSelection) {
        asking = nil
        appState.ask(StudyGuideQuestion(block: selection.block, explanationId: selection.explanationId, selection: selection.text, prompt: prompt),
                     interview: interviewId)
    }

    private func perform(_ action: StudyGuidePage.Action, on id: UUID) {
        switch action {
        case .retry: appState.retryExplanation(id, interview: interviewId)
        case .remove: remove(id)
        case .delete: deleting = id
        }
    }

    private func remove(_ id: UUID) {
        do {
            try appState.removeExplanation(id, interview: interviewId)
        } catch {
            failure = String(localized: "Could not delete the explanation: \(error.localizedDescription)")
        }
    }

    private func loadExplanations() {
        do {
            try appState.loadExplanations(for: interviewId)
            unreadableExplanations = nil
        } catch {
            unreadableExplanations = error.localizedDescription
        }
    }

    private func export(_ markdown: String, title: String) {
        let panel = NSSavePanel()
        let name = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        panel.nameFieldStringValue = String(localized: "\(name) — study guide.md")
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let exported = StudyGuideDocument(markdown).markdown(with: entries.compactMap(\.explanation))
            try Data(exported.utf8).write(to: url, options: .atomic)
        } catch {
            failure = String(localized: "Could not export: \(error.localizedDescription)")
        }
    }
}
