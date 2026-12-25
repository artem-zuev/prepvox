import SwiftUI
import WebKit
import PrepvoxCore

@Observable @MainActor
final class StudyGuidePage {
    enum Action: String {
        case retry, remove, delete
    }

    let web: WebPage
    private(set) var isLoaded = false
    private(set) var selection: StudyGuideSelection?
    var onAction: (Action, UUID) -> Void = { _, _ in }

    private static let world = WKContentWorld.world(name: "Prepvox")

    init() {
        let content = WKUserContentController()
        web = WebPage.offline(userContentController: content)
        content.add(MessageHandler { [weak self] in self?.receive($0) }, contentWorld: Self.world, name: "reader")
        content.addUserScript(WKUserScript(source: StudyGuideScript.source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
    }

    func load(_ document: StudyGuideDocument) async {
        isLoaded = false
        selection = nil
        let body = document.blockHTML.enumerated().map { "<div data-block=\"\($0.offset)\">\($0.element)</div>" }.joined()
        let events = web.load(html: WebPage.offlineDocument(body: body, style: Self.style))
        do { for try await _ in events {} } catch { return }
        isLoaded = true
    }

    func show(_ entries: [ExplanationEntry]) async {
        _ = try? await web.callJavaScript("showExplanations(entries)", arguments: ["entries": entries.map(Self.values)], contentWorld: Self.world)
    }

    private func receive(_ message: [String: Any]) {
        if let action = (message["type"] as? String).flatMap(Action.init), let id = (message["id"] as? String).flatMap(UUID.init) {
            onAction(action, id)
        } else {
            selection = StudyGuideSelection(message: message)
        }
    }

    private static func values(_ entry: ExplanationEntry) -> [String: Any] {
        let question = entry.question
        let date = question.askedAt.formatted(date: .abbreviated, time: .shortened)
        var values: [String: Any] = [
            "id": question.id.uuidString,
            "block": question.block,
            "prompt": question.prompt,
            "about": "\(date) · “\(StudyGuideQuestion.excerpt(question.selection))”",
        ]
        switch entry.state {
        case .writing:
            values["state"] = "writing"
            values["text"] = String(localized: "Writing the explanation…")
            values["buttons"] = [[String: String]]()
        case .failed(let message):
            values["state"] = "failed"
            values["text"] = message
            values["buttons"] = [button(.retry, String(localized: "Try again")), button(.remove, String(localized: "Remove"))]
        case .ready(let answer):
            values["state"] = "ready"
            values["html"] = MarkdownHTML.render(answer)
            values["buttons"] = [button(.delete, String(localized: "Delete explanation…"))]
        }
        return values
    }

    private static func button(_ action: Action, _ title: String) -> [String: String] {
        ["action": action.rawValue, "title": title]
    }

    private final class MessageHandler: NSObject, WKScriptMessageHandler {
        private let receive: ([String: Any]) -> Void

        init(receive: @escaping ([String: Any]) -> Void) {
            self.receive = receive
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            if let body = message.body as? [String: Any] { receive(body) }
        }
    }

    private static let style = """
    :root { color-scheme: light dark; overflow-anchor: none; }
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
    aside { margin: 16px 0; padding: 12px 16px; border-radius: 10px; background: rgba(10, 132, 255, 0.1); }
    aside .prompt { margin: 0; font-weight: 600; white-space: pre-wrap; overflow-wrap: anywhere; }
    aside .about { margin: 2px 0 10px; font-size: 12px; opacity: 0.65; overflow-wrap: anywhere; }
    aside h1, aside h2 { font-size: 17px; margin: 20px 0 8px; padding: 0; border: none; }
    aside.writing .text { opacity: 0.65; }
    aside.failed .text { color: #ff453a; }
    aside footer { display: flex; gap: 12px; margin-top: 8px; user-select: none; -webkit-user-select: none; }
    aside button { font: 12px -apple-system, sans-serif; color: inherit; opacity: 0.75; background: rgba(128, 128, 128, 0.18); border: none; border-radius: 6px; padding: 4px 10px; }
    aside button:hover { opacity: 1; }
    """
}
