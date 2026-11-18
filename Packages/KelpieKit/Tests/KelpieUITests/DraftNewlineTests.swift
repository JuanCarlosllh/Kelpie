@testable import KelpieUI
import Testing

/// Shift-Return types a line break where the caret is, as any Mac text field does.
struct DraftNewlineTests {
    @Test func aCaretInTheMiddleSplitsTheLineThere() {
        let text = "fix the login"
        let caret = text.index(text.startIndex, offsetBy: 7)

        let typed = DraftNewline.insert(into: text, replacing: caret ..< caret)

        #expect(typed.text == "fix the\n login")
        #expect(typed.text[..<typed.caret] == "fix the\n")
    }

    @Test func aSelectionIsReplacedByTheBreak() {
        let text = "one two three"
        let start = text.index(text.startIndex, offsetBy: 3)
        let end = text.index(start, offsetBy: 4)

        let typed = DraftNewline.insert(into: text, replacing: start ..< end)

        #expect(typed.text == "one\n three")
        #expect(typed.text[..<typed.caret] == "one\n")
    }

    @Test func withoutACaretTheBreakGoesAtTheEnd() {
        let typed = DraftNewline.insert(into: "done", replacing: nil)

        #expect(typed.text == "done\n")
        #expect(typed.caret == typed.text.endIndex)
    }
}
