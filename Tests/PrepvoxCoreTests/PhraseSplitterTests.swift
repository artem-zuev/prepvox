import Testing
@testable import PrepvoxCore

@Suite struct PhraseSplitterTests {
    @Test func holdsPhraseUntilWhitespaceFollowsTerminator() {
        var splitter = PhraseSplitter()
        #expect(splitter.append("Hello. How") == ["Hello."])
        #expect(splitter.append(" are you?") == [])
        #expect(splitter.flush() == "How are you?")
    }

    @Test func splitsMultiplePhrasesInOneDelta() {
        var splitter = PhraseSplitter()
        #expect(splitter.append("Great! Next question. ") == ["Great!", "Next question."])
    }

    @Test func doesNotSplitBeforeLowercaseWord() {
        var splitter = PhraseSplitter()
        #expect(splitter.append("We use e.g. Kafka here. ") == ["We use e.g. Kafka here."])
    }

    @Test func doesNotSplitInsideNumbers() {
        var splitter = PhraseSplitter()
        #expect(splitter.append("It costs 3.5 euros. ") == ["It costs 3.5 euros."])
    }

    @Test func doesNotSplitEllipsisBeforeLowercase() {
        var splitter = PhraseSplitter()
        #expect(splitter.append("Wait... really? ") == ["Wait... really?"])
    }

    @Test func cutsLongTextAtLastComma() {
        var splitter = PhraseSplitter(maxLength: 160)
        let text = Array(repeating: "alpha beta", count: 20).joined(separator: ", ")
        let phrases = splitter.append(text)
        #expect(phrases.count == 1)
        #expect(phrases[0].hasSuffix(","))
        #expect(phrases[0].count <= 160)
        #expect(splitter.flush() != nil)
    }

    @Test func cutsLongTextWithoutCommasAtSpace() {
        var splitter = PhraseSplitter(maxLength: 160)
        let text = Array(repeating: "word", count: 50).joined(separator: " ")
        let phrases = splitter.append(text)
        #expect(phrases.count == 1)
        #expect(phrases[0].count <= 160)
        #expect(phrases[0].hasSuffix("word"))
    }

    @Test func flushOnEmptyReturnsNil() {
        var splitter = PhraseSplitter()
        #expect(splitter.flush() == nil)
    }

    @Test func whitespaceOnlyDeltasProduceNothing() {
        var splitter = PhraseSplitter()
        #expect(splitter.append("  \n ") == [])
        #expect(splitter.flush() == nil)
    }
}
