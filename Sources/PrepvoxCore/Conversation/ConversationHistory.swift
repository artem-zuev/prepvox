import Foundation

public struct ConversationHistory: Sendable, Equatable {
    public private(set) var messages: [Message]
    public let mode: SessionMode

    public init(openingLine: String, mode: SessionMode = .interview) {
        self.mode = mode
        messages = [
            Message(role: .user, content: Self.startMarker(mode)),
            Message(role: .assistant, content: openingLine),
        ]
    }

    private static func startMarker(_ mode: SessionMode) -> String {
        switch mode {
        case .interview: "[Interview starts]"
        case .placement: "[Level check starts]"
        case .lesson: "[Lesson starts]"
        }
    }

    private var silenceMarker: String {
        mode == .interview ? "[The candidate said nothing]" : "[The student said nothing]"
    }

    public func messages(withCandidate text: String, note: TimeNote) -> [Message] {
        var copy = self
        copy.appendCandidate(text, note: note)
        return copy.messages
    }

    public mutating func appendCandidate(_ text: String, note: TimeNote) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = trimmed.isEmpty ? silenceMarker : trimmed
        append(Message(role: .user, content: "\(answer)\n\n<time>\(note.text)</time>"))
    }

    public mutating func appendInterviewer(_ text: String, interrupted: Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || interrupted else { return }
        let content = interrupted ? "\(trimmed) [interrupted by the candidate]" : trimmed
        append(Message(role: .assistant, content: content))
    }

    private mutating func append(_ message: Message) {
        if let last = messages.last, last.role == message.role {
            messages[messages.count - 1].content = "\(last.content)\n\n\(message.content)"
        } else {
            messages.append(message)
        }
    }
}
