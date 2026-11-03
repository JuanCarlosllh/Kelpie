import Foundation
import KelpieCore
import Testing

/// A mark must point the reader at what changed inside a line, and never paint a line that was rewritten whole.
struct WordDiffTests {
    @Test func aChangedKeywordIsTheOnlyMarkOnBothLines() {
        let changes = WordDiff.changes(old: "let a = 1", new: "var a = 1")

        #expect(changes.old == [NSRange(location: 0, length: 3)])
        #expect(changes.new == [NSRange(location: 0, length: 3)])
    }

    @Test func linesThatShareLessThanHalfOfTheirTextAreNotMarked() {
        let changes = WordDiff.changes(old: "return nil", new: "for item in list {")

        #expect(changes.old.isEmpty)
        #expect(changes.new.isEmpty)
    }

    @Test func aLineOfMoreThanTwoHundredTokensIsNotMarked() {
        let long = String(repeating: "x ", count: 101)
        let changes = WordDiff.changes(old: long, new: long + "y")

        #expect(changes.old.isEmpty)
        #expect(changes.new.isEmpty)
    }

    /// The text view counts UTF-16, so an accent before the change and an emoji in it must not shift the mark.
    @Test func marksCountUTF16() {
        let changes = WordDiff.changes(old: "let café = \"👍\"", new: "let café = \"👎\"")

        #expect(changes.old == [NSRange(location: 12, length: 2)])
        #expect(changes.new == [NSRange(location: 12, length: 2)])
    }

    @Test func anIndentationChangeMarksTheWhitespace() {
        let changes = WordDiff.changes(old: "    foo()", new: "\tfoo()")

        #expect(changes.old == [NSRange(location: 0, length: 4)])
        #expect(changes.new == [NSRange(location: 0, length: 1)])
    }

    @Test func changedWordsThatOnlyWhitespaceSeparatesReadAsOneMark() {
        let changes = WordDiff.changes(old: "configuration.value = old thing", new: "configuration.value = new stuff")

        #expect(changes.old == [NSRange(location: 22, length: 9)])
        #expect(changes.new == [NSRange(location: 22, length: 9)])
    }

    @Test func equalLinesHaveNoMarks() {
        let changes = WordDiff.changes(old: "let a = 1", new: "let a = 1")

        #expect(changes.old.isEmpty)
        #expect(changes.new.isEmpty)
    }
}
