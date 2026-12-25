import SwiftUI
import WebKit

extension WebPage {
    static func offline(userContentController: WKUserContentController = WKUserContentController()) -> WebPage {
        var configuration = WebPage.Configuration()
        configuration.userContentController = userContentController
        configuration.loadsSubresources = false
        configuration.defaultNavigationPreferences.allowsContentJavaScript = false
        return WebPage(configuration: configuration, navigationDecider: BlankOnly())
    }

    static func offlineDocument(body: String, style: String) -> String {
        """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
        <style>\(style)</style>
        </head><body>\(body)</body></html>
        """
    }

    private struct BlankOnly: WebPage.NavigationDeciding {
        func decidePolicy(for action: WebPage.NavigationAction, preferences: inout WebPage.NavigationPreferences) async -> WKNavigationActionPolicy {
            action.request.url?.absoluteString == "about:blank" ? .allow : .cancel
        }
    }
}
