import Foundation

public enum CardHTML {
    private static let classes: Set<String> = ["rule", "example", "fix", "wrong", "right"]

    private static let allowedTags: Set<String> = [
        "h3", "h4", "p", "ul", "ol", "li", "table", "thead", "tbody", "tr", "th", "td",
        "b", "strong", "i", "em", "u", "br", "div", "span",
    ]
    private static let droppedTags: Set<String> = [
        "head", "script", "style", "noscript", "template", "iframe", "frame", "frameset", "object", "embed", "applet",
        "img", "picture", "source", "video", "audio", "track", "canvas", "svg", "math", "link", "meta", "base",
        "form", "input", "button", "select", "textarea",
    ]

    public static func sanitize(_ html: String) -> String {
        guard let document = try? XMLDocument(xmlString: html, options: [.documentTidyHTML]),
              let body = document.rootElement()?.children?.first(where: { $0.localName == "body" })
        else { return "" }
        return (body.children ?? []).map(render).joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func render(_ node: XMLNode) -> String {
        switch node.kind {
        case .text:
            return escape(node.stringValue ?? "")
        case .element:
            guard let element = node as? XMLElement, let name = element.localName?.lowercased(),
                  !droppedTags.contains(name) else { return "" }
            let inner = (element.children ?? []).map(render).joined()
            guard allowedTags.contains(name) else { return inner }
            if name == "br" { return "<br>" }
            let names = (element.attribute(forName: "class")?.stringValue ?? "")
                .split(separator: " ").map(String.init).filter(classes.contains)
            let classAttribute = names.isEmpty ? "" : " class=\"\(names.joined(separator: " "))\""
            return "<\(name)\(classAttribute)>\(inner)</\(name)>"
        default:
            return ""
        }
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
