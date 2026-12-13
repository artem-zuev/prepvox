import Foundation


public struct PhraseSplitter: Sendable {
    private let maxLength: Int
    private var buffer = ""

    public init(maxLength: Int = 160) {
        self.maxLength = maxLength
    }

    public mutating func append(_ delta: String) -> [String] {
        buffer += delta
        var phrases: [String] = []
        while let end = sentenceEnd() {
            emit(upTo: end, into: &phrases)
        }
        while buffer.count > maxLength, let end = lengthCut() {
            emit(upTo: end, into: &phrases)
        }
        return phrases
    }

    public mutating func flush() -> String? {
        let rest = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        buffer = ""
        return rest.isEmpty ? nil : rest
    }

    private mutating func emit(upTo end: String.Index, into phrases: inout [String]) {
        let phrase = buffer[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
        buffer = String(buffer[end...].drop { $0.isWhitespace })
        if !phrase.isEmpty { phrases.append(phrase) }
    }

    private func sentenceEnd() -> String.Index? {
        var index = buffer.startIndex
        while index < buffer.endIndex {
            guard ".?!".contains(buffer[index]) else {
                index = buffer.index(after: index)
                continue
            }
            var end = index
            while end < buffer.endIndex, ".?!".contains(buffer[end]) {
                end = buffer.index(after: end)
            }
            guard end < buffer.endIndex, buffer[end].isWhitespace else {
                index = end
                continue
            }
            let next = buffer[end...].first { !$0.isWhitespace }
            if let next, next.isLowercase || endsDottedAbbreviation(before: end) {
                index = end
                continue
            }
            return end
        }
        return nil
    }

    private func endsDottedAbbreviation(before end: String.Index) -> Bool {
        let chars = Array(buffer[..<end].suffix(4))
        return chars.count == 4 && chars[0].isLetter && chars[1] == "." && chars[2].isLetter && chars[3] == "."
    }

    private func lengthCut() -> String.Index? {
        let limit = buffer.index(buffer.startIndex, offsetBy: maxLength)
        let head = buffer[..<limit]
        if let comma = head.range(of: ", ", options: .backwards) {
            return buffer.index(after: comma.lowerBound)
        }
        return head.lastIndex(of: " ")
    }
}
