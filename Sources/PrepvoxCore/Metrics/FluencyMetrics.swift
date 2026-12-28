import Foundation

public struct FluencyMetrics: Equatable, Sendable {
    public var wordsPerMinute: Double?
    public var longPauses: Int
    public var fillerCount: [String: Int]
    var lowConfidenceWords: [String]

    private static let longPauseThreshold: TimeInterval = 2.0
    private static let lowConfidenceThreshold = 0.5
    private static let englishFillers = Fillers(
        single: ["um", "uh", "er", "erm", "ah", "basically", "actually", "like"],
        phrases: ["you know", "sort of", "kind of", "i mean"]
    )
    private static let germanFillers = Fillers(
        single: ["äh", "ähm", "öh", "öhm", "hm", "quasi", "sozusagen"],
        phrases: []
    )
    private static let frenchFillers = Fillers(
        single: ["euh", "heu", "bah", "ben", "hein"],
        phrases: ["en fait", "du coup"]
    )
    private static let spanishFillers = Fillers(
        single: ["eh", "em", "ehm"],
        phrases: ["o sea"]
    )
    private static let italianFillers = Fillers(
        single: ["eh", "ehm", "cioè", "insomma", "praticamente"],
        phrases: []
    )
    private static let portugueseFillers = Fillers(
        single: ["ahn", "hã", "hum", "né"],
        phrases: ["quer dizer", "sei lá", "tipo assim"]
    )
    private static let russianFillers = Fillers(
        single: ["э", "эм", "мм", "ну", "типа", "короче"],
        phrases: ["как бы", "так сказать", "в общем", "это самое"]
    )

    private struct Fillers {
        let single: Set<String>
        let phrases: Set<String>
    }

    public static func compute(turns: [Turn], language: String) -> FluencyMetrics {
        let candidateTurns = turns.filter { $0.speaker == .candidate }
        let timedTurns = candidateTurns.compactMap { $0.words }.filter { $0.count >= 2 }

        let totalWords = timedTurns.reduce(0) { $0 + $1.count }
        let totalTime = timedTurns.reduce(0.0) { $0 + ($1.last!.end - $1.first!.start) }
        let wordsPerMinute = totalTime > 0 ? Double(totalWords) / totalTime * 60 : nil

        let allWords = candidateTurns.compactMap { $0.words }
        let longPauses = allWords.reduce(0) { total, words in
            total + zip(words, words.dropFirst()).filter { $1.start - $0.end > longPauseThreshold }.count
        }

        var seen = Set<String>()
        var lowConfidence: [String] = []
        for word in allWords.joined() {
            guard let confidence = word.confidence, confidence < lowConfidenceThreshold else { continue }
            let normalized = normalize(word.text)
            if !normalized.isEmpty, seen.insert(normalized).inserted { lowConfidence.append(normalized) }
        }

        return FluencyMetrics(
            wordsPerMinute: wordsPerMinute,
            longPauses: longPauses,
            fillerCount: countFillers(in: candidateTurns.map(\.text), fillers: fillers(for: language)),
            lowConfidenceWords: lowConfidence
        )
    }

    private static func normalize(_ token: String) -> String {
        token.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.symbols))
    }

    private static func fillers(for language: String) -> Fillers {
        switch Locale(identifier: language).language.languageCode {
        case .german: germanFillers
        case .french: frenchFillers
        case .spanish: spanishFillers
        case .italian: italianFillers
        case .portuguese: portugueseFillers
        case .russian: russianFillers
        default: englishFillers
        }
    }

    private static func countFillers(in texts: [String], fillers: Fillers) -> [String: Int] {
        var counts: [String: Int] = [:]
        for text in texts {
            let tokens = text.split(whereSeparator: \.isWhitespace).map { normalize(String($0)) }.filter { !$0.isEmpty }
            var index = 0
            while index < tokens.count {
                if index + 1 < tokens.count, fillers.phrases.contains("\(tokens[index]) \(tokens[index + 1])") {
                    counts["\(tokens[index]) \(tokens[index + 1])", default: 0] += 1
                    index += 2
                } else {
                    if fillers.single.contains(tokens[index]) { counts[tokens[index], default: 0] += 1 }
                    index += 1
                }
            }
        }
        return counts
    }
}
