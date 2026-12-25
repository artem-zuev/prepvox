import SwiftUI
import WebKit
import PrepvoxCore

struct PracticeCardView: View {
    let card: String
    @State private var page = WebPage.offline()

    var body: some View {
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
        .task(id: card) {
            let events = page.load(html: WebPage.offlineDocument(body: MarkdownHTML.render(card), style: Self.style))
            do { for try await _ in events {} } catch {}
        }
    }

    private static let style = """
    :root { color-scheme: light dark; }
    body { font: 15px/1.5 -apple-system, sans-serif; margin: 0; padding: 14px 18px 20px; overflow-wrap: break-word; }
    h1, h2, h3 { font-size: 18px; line-height: 1.3; margin: 0 0 10px; }
    h4, h5, h6 { font-size: 15px; margin: 14px 0 6px; }
    p { margin: 8px 0; }
    ul, ol { padding-left: 20px; }
    li > p { margin: 4px 0; }
    code { font: 13px/1.45 ui-monospace, Menlo, monospace; background: rgba(128, 128, 128, 0.15); border-radius: 4px; padding: 1px 4px; }
    pre { background: rgba(128, 128, 128, 0.12); border-radius: 8px; padding: 10px 12px; overflow-x: auto; }
    pre code { font-size: 12px; background: none; padding: 0; }
    blockquote { margin: 10px 0; padding: 2px 0 2px 12px; border-left: 3px solid rgba(10, 132, 255, 0.6); }
    table { font-size: 13px; border-collapse: collapse; display: block; overflow-x: auto; margin: 10px 0; }
    th, td { border: 1px solid rgba(128, 128, 128, 0.35); padding: 4px 7px; text-align: left; vertical-align: top; }
    th { background: rgba(128, 128, 128, 0.12); }
    """
}
