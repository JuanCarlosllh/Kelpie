@testable import KelpieCore
import Testing

struct TerminalTextTests {
    @Test func everythingIsReturnedWhenNoLimitIsGiven() {
        #expect(TerminalText("a\nb\nc", lines: nil) == TerminalText(text: "a\nb\nc", truncated: false))
    }

    @Test func onlyTheLastLinesAreKept() {
        #expect(TerminalText("a\nb\nc", lines: 2) == TerminalText(text: "b\nc", truncated: false))
    }

    /// A file tab can hold Windows line endings, where Swift sees one character for the pair.
    @Test func windowsLineEndingsCountAsLinesAndSurviveTheCut() {
        #expect(TerminalText("one\r\ntwo\r\nthree", lines: 2) == TerminalText(text: "two\r\nthree", truncated: false))
    }

    @Test func emptyRowsBelowTheCursorDoNotCountAsLines() {
        #expect(TerminalText("a\nb\nprompt$\n\n   \n\n", lines: 2) == TerminalText(text: "b\nprompt$", truncated: false))
    }

    @Test func oversizedTextKeepsWholeTrailingLinesAndSaysItWasCut() {
        let text = TerminalText("first line\nsecond\nthird", lines: nil, maxBytes: 14)

        #expect(text == TerminalText(text: "second\nthird", truncated: true))
    }

    @Test func aSingleOversizedLineKeepsItsEndWithoutSplittingCharacters() {
        let text = TerminalText("ééééé", lines: nil, maxBytes: 5)

        #expect(text == TerminalText(text: "éé", truncated: true))
    }

    @Test func theDefaultCapIsEightMebibytes() {
        #expect(TerminalText.maxBytes == 8 * 1024 * 1024)
    }
}
