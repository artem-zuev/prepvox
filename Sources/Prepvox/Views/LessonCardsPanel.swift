import SwiftUI
import WebKit
import PrepvoxCore

struct LessonCardsPanel: View {
    let plan: InterviewPlan
    let elapsedSeconds: Int
    @State private var browsed: Int?
    @State private var page = Self.makePage()

    private var cards: [Int] { plan.cardBlocks }
    private var current: Int { plan.cardIndex(at: TimeInterval(elapsedSeconds)) ?? 0 }
    private var shown: Int { min(browsed ?? current, cards.count - 1) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button("Previous card", systemImage: "chevron.left") { browsed = shown - 1 }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .disabled(shown == 0)
                VStack(spacing: 2) {
                    Text(plan.blocks[cards[shown]].title)
                        .font(.headline)
                        .lineLimit(1)
                    Text("Card \(shown + 1) of \(cards.count)")
                        .font(.caption)
                        .foregroundStyle(shown == current ? Color.accentColor : .secondary)
                }
                .frame(maxWidth: .infinity)
                Button("Next card", systemImage: "chevron.right") { browsed = shown + 1 }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .disabled(shown == cards.count - 1)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .padding(12)
            Divider()
            WebView(page)
        }
        .onChange(of: current) { browsed = nil }
        .task(id: shown) {
            let events = page.load(html: Self.document(plan.blocks[cards[shown]].card ?? ""))
            do { for try await _ in events {} } catch {}
        }
    }

    private struct BlankOnly: WebPage.NavigationDeciding {
        func decidePolicy(for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences) async -> WKNavigationActionPolicy {
            action.request.url?.absoluteString == "about:blank" ? .allow : .cancel
        }
    }

    private static func makePage() -> WebPage {
        var configuration = WebPage.Configuration()
        configuration.loadsSubresources = false
        configuration.defaultNavigationPreferences.allowsContentJavaScript = false
        return WebPage(configuration: configuration, navigationDecider: BlankOnly())
    }

    private static func document(_ card: String) -> String {
        """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
        <style>\(style)</style>
        </head><body>\(card)</body></html>
        """
    }

    private static let style = """
    :root { color-scheme: light dark; }
    body { font: 15px/1.5 -apple-system, sans-serif; margin: 0; padding: 16px 18px; }
    h3 { font-size: 18px; margin: 0 0 12px; }
    h4 { font-size: 15px; margin: 14px 0 6px; }
    p { margin: 8px 0; }
    ul, ol { padding-left: 20px; }
    .rule { background: rgba(10, 132, 255, 0.12); border-radius: 10px; padding: 10px 12px; margin: 10px 0; }
    .example { border-left: 3px solid rgba(48, 209, 88, 0.8); padding: 4px 0 4px 10px; margin: 8px 0; }
    .fix { background: rgba(255, 159, 10, 0.12); border-radius: 10px; padding: 8px 12px; margin: 10px 0; }
    .wrong { color: #ff453a; text-decoration: line-through; }
    .right { color: #30d158; font-weight: 600; }
    table { border-collapse: collapse; width: 100%; margin: 10px 0; }
    th, td { border: 1px solid rgba(128, 128, 128, 0.35); padding: 5px 8px; text-align: left; }
    th { background: rgba(128, 128, 128, 0.12); }
    """
}
