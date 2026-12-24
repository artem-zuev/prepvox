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

    var body: some View {
        let exists = appState.hasStudyGuide(interviewId)
        HStack(spacing: 12) {
            if exists {
                Button { openWindow(id: "study-guide", value: interviewId) } label: {
                    Label("Open study guide", systemImage: "book")
                }
                .buttonStyle(.borderedProminent)
            }
            switch appState.studyGuideStatus[interviewId] {
            case .writing(let words):
                ProgressView().controlSize(.small)
                Group {
                    if words > 0 { Text("Writing the study guide… \(words) words") } else { Text("Writing the study guide…") }
                }
                .foregroundStyle(.secondary)
            case .failed(let message):
                Text(message).foregroundStyle(.red)
                Button("Try again") { appState.writeStudyGuide(for: interviewId) }
            case nil where exists:
                Button("Write again…") { confirmingRewrite = true }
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
            Text("The new study guide replaces the current one once it is written. Until then the current one stays open to read.")
        }
    }
}

struct StudyGuideView: View {
    let interviewId: UUID
    @Environment(AppState.self) private var appState
    @State private var page = WebPage.offline()
    @State private var markdown: String?
    @State private var failure: String?

    private var interview: Interview? { appState.interviews.first { $0.id == interviewId } }

    var body: some View {
        Group {
            if let interview, let markdown {
                VStack(spacing: 0) {
                    WebView(page)
                    Divider()
                    Label("Written by a model. Check the details against the official documentation.", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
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
            let latest = appState.storage.loadStudyGuide(interviewId: interviewId)
            guard latest != markdown else { return }
            markdown = latest
            guard let latest else { return }
            let events = page.load(html: WebPage.offlineDocument(body: MarkdownHTML.render(latest), style: Self.style))
            do { for try await _ in events {} } catch {}
        }
        .alert(failure ?? "", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") {}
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
            try Data(markdown.utf8).write(to: url, options: .atomic)
        } catch {
            failure = String(localized: "Could not export: \(error.localizedDescription)")
        }
    }

    private static let style = """
    :root { color-scheme: light dark; }
    body { font: 15px/1.6 -apple-system, sans-serif; max-width: 760px; margin: 0 auto; padding: 24px 32px 48px; }
    h1 { font-size: 26px; line-height: 1.25; margin: 0 0 16px; }
    h2 { font-size: 21px; line-height: 1.3; margin: 40px 0 12px; padding-bottom: 6px; border-bottom: 1px solid rgba(128, 128, 128, 0.3); }
    h3 { font-size: 17px; margin: 26px 0 8px; }
    h4, h5, h6 { font-size: 15px; margin: 18px 0 6px; }
    p { margin: 10px 0; }
    ul, ol { padding-left: 24px; }
    li > p { margin: 4px 0; }
    code { font: 13px/1.45 ui-monospace, Menlo, monospace; background: rgba(128, 128, 128, 0.15); border-radius: 4px; padding: 1px 4px; }
    pre { font-size: 13px; line-height: 1.45; background: rgba(128, 128, 128, 0.12); border-radius: 8px; padding: 12px 14px; overflow-x: auto; }
    pre code { background: none; padding: 0; }
    blockquote { margin: 12px 0; padding: 2px 0 2px 14px; border-left: 3px solid rgba(10, 132, 255, 0.6); }
    table { border-collapse: collapse; display: block; overflow-x: auto; margin: 14px 0; }
    th, td { border: 1px solid rgba(128, 128, 128, 0.35); padding: 6px 10px; text-align: left; vertical-align: top; }
    th { background: rgba(128, 128, 128, 0.12); }
    hr { border: none; border-top: 1px solid rgba(128, 128, 128, 0.35); margin: 28px 0; }
    """
}
