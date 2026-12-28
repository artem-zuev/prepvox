import Testing
@testable import PrepvoxCore

private func turn(_ id: Int, _ speaker: Speaker = .candidate, text: String = "", words: [TimedWord]? = nil) -> Turn {
    Turn(id: id, speaker: speaker, text: text, translation: nil, startedAt: 0, endedAt: 0, interrupted: false, audioFile: nil, words: words, timings: nil)
}

private func word(_ text: String, _ start: Double, _ end: Double, _ confidence: Double? = nil) -> TimedWord {
    TimedWord(text: text, start: start, end: end, confidence: confidence)
}

@Suite struct FluencyMetricsTests {
    @Test func wordsPerMinuteFromTimings() {
        let first = turn(1, words: [word("a", 0, 1), word("b", 1, 2), word("c", 2, 10)])
        let second = turn(3, words: [word("d", 20, 21), word("e", 21, 30)])
        let metrics = FluencyMetrics.compute(turns: [first, second], language: "en-US")
        #expect(metrics.wordsPerMinute == 5.0 / 20.0 * 60)
    }

    @Test func wpmNilWithoutTimings() {
        let metrics = FluencyMetrics.compute(turns: [turn(1, text: "hello there"), turn(2, words: [word("solo", 0, 1)])], language: "en-US")
        #expect(metrics.wordsPerMinute == nil)
    }

    @Test func countsLongPauses() {
        let words = [word("a", 0, 1), word("b", 3.5, 4), word("c", 6, 7), word("d", 9.1, 10)]
        let metrics = FluencyMetrics.compute(turns: [turn(1, words: words)], language: "en-US")
        #expect(metrics.longPauses == 2)
    }

    @Test func countsFillersAndPhrases() {
        let metrics = FluencyMetrics.compute(turns: [turn(1, text: "Um, I mean, it was, like, you know, basically fine")], language: "en-US")
        #expect(metrics.fillerCount == ["um": 1, "i mean": 1, "like": 1, "you know": 1, "basically": 1])
    }

    @Test func countsRussianFillersAndPhrases() {
        let text = "Ну, я как бы работал с Kafka, типа два года. В общем, это самое, короче, эм, всё как надо"
        let metrics = FluencyMetrics.compute(turns: [turn(1, text: text)], language: "ru-RU")
        #expect(metrics.fillerCount == ["ну": 1, "как бы": 1, "типа": 1, "в общем": 1, "это самое": 1, "короче": 1, "эм": 1])
    }

    @Test(arguments: [
        ("de-DE", "Ähm, er hat quasi alles getan, um den Fehler zu finden", ["ähm": 1, "quasi": 1]),
        ("fr-FR", "Euh, en fait, on a migré vers Kafka, ben, en deux mois", ["euh": 1, "en fait": 1, "ben": 1]),
        ("es-ES", "Eh, o sea, migramos a Kafka en dos meses", ["eh": 1, "o sea": 1]),
        ("it-IT", "Ehm, cioè, siamo passati a Kafka in due mesi", ["ehm": 1, "cioè": 1]),
        ("pt-BR", "Hum, quer dizer, migramos para o Kafka, né", ["hum": 1, "quer dizer": 1, "né": 1]),
        ("ru", "Um, I mean, ну, типа", ["ну": 1, "типа": 1]),
    ]) func fillersFollowTheInterviewLanguage(language: String, text: String, expected: [String: Int]) {
        #expect(FluencyMetrics.compute(turns: [turn(1, text: text)], language: language).fillerCount == expected)
    }

    @Test func lowConfidenceWordsUnique() {
        let words = [word("Kafka,", 0, 1, 0.3), word("is", 1, 2, 0.9), word("kafka", 2, 3, 0.2), word("Redis", 3, 4, 0.49), word("ok", 4, 5, nil)]
        let metrics = FluencyMetrics.compute(turns: [turn(1, words: words)], language: "en-US")
        #expect(metrics.lowConfidenceWords == ["kafka", "redis"])
    }

    @Test func ignoresInterviewerTurns() {
        let interviewer = turn(0, .interviewer, text: "um like you know", words: [word("a", 0, 1, 0.1), word("b", 10, 11, 0.1)])
        let metrics = FluencyMetrics.compute(turns: [interviewer], language: "en-US")
        #expect(metrics.wordsPerMinute == nil)
        #expect(metrics.longPauses == 0)
        #expect(metrics.fillerCount.isEmpty)
        #expect(metrics.lowConfidenceWords.isEmpty)
    }
}
