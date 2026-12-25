import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct MarkedReplyTests {
    private func read(_ deltas: [String], allowed: Set<TutorMark> = Set(TutorMark.allCases)) throws -> (mark: TutorMark?, text: String) {
        var reply = MarkedReply(allowed: allowed)
        let text = try deltas.map { try reply.spokenText(in: $0) }.joined()
        return (reply.mark, text)
    }

    @Test(arguments: [
        ["[correct]\nWell done. Next?"],
        ["[", "corr", "ect", "]", "\n", "Well done.", " Next?"],
        ["\n [correct]", "\n\nWell", " done. Next?"],
        ["[Correct] Well done. Next?"],
    ]) func markIsCutOff(_ deltas: [String]) throws {
        let reply = try read(deltas)
        #expect(reply.mark == .correct)
        #expect(reply.text.trimmingCharacters(in: .whitespacesAndNewlines) == "Well done. Next?")
    }

    @Test(arguments: TutorMark.allCases) func everyMarkSurvivesAnySplit(_ mark: TutorMark) throws {
        let reply = try read("\(mark.line)\nText".map(String.init))
        #expect(reply.mark == mark)
        #expect(reply.text.trimmingCharacters(in: .whitespacesAndNewlines) == "Text")
    }

    @Test(arguments: ["Well done.", "correct\nWell done.", "[great]\nWell done.", "[]\nText", "**[correct]**\nText",
                      "[" + String(repeating: "a", count: 60)]) func garbageThrows(_ text: String) {
        #expect(throws: LLMError.decoding(text)) { try read([text]) }
    }

    @Test func markThatIsNotAllowedNowThrows() {
        #expect(throws: LLMError.decoding("[unclear]\nWhat?")) { try read(["[unclear]\nWhat?"], allowed: [.correct]) }
    }

    @Test func unfinishedMarkAndEmptyTextGiveNothingToSay() throws {
        #expect(try read(["[corr"]).mark == nil)
        #expect(try read(["[corr"]).text == "")
        let empty = try read(["[correct]", "\n"])
        #expect(empty.mark == .correct)
        #expect(empty.text.trimmingCharacters(in: .whitespacesAndNewlines) == "")
    }
}
