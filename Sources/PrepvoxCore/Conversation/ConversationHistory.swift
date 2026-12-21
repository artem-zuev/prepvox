import Foundation

public struct ConversationHistory: Sendable, Equatable {
    private(set) var messages: [Message]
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

    static func interrupted(_ text: String, mode: SessionMode) -> String {
        "\(text) \(interruptionMarker(mode))"
    }

    static func interruptionMarker(_ mode: SessionMode) -> String {
        mode == .interview ? "[interrupted by the candidate]" : "[interrupted by the student]"
    }

    private var silenceMarker: String {
        mode == .interview ? "[The candidate said nothing]" : "[The student said nothing]"
    }

    func messages(withCandidate text: String, note: TimeNote) -> [Message] {
        var copy = self
        copy.appendCandidate(text, note: note)
        return copy.messages
    }

    mutating func appendCandidate(_ text: String, note: TimeNote) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = trimmed.isEmpty ? silenceMarker : trimmed
        append(Message(role: .user, content: "\(answer)\n\n<time>\(note.text)</time>"))
    }

    mutating func appendInterviewer(_ text: String, interrupted: Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || interrupted else { return }
        let content = interrupted ? Self.interrupted(trimmed, mode: mode) : trimmed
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
