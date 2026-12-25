import Foundation

struct StudyGuideSelection: Equatable {
    let text: String
    let block: Int
    let explanationId: UUID?
    let end: CGPoint

    init?(message: [String: Any]) {
        guard let text = message["text"] as? String, let block = message["block"] as? Int,
              let x = message["x"] as? Double, let y = message["y"] as? Double else { return nil }
        self.text = text
        self.block = block
        explanationId = (message["explanation"] as? String).flatMap(UUID.init)
        end = CGPoint(x: x, y: y)
    }
}
