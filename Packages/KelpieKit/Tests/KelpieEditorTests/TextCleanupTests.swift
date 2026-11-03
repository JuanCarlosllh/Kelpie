import Foundation
@testable import KelpieEditor
import Testing

/// A save with cleanup must change only whitespace at line ends and the last newline, or it rewrites the user's code.
struct TextCleanupTests {
    private func cleaned(_ text: String, trimming: Bool = true, finalNewline: Bool = true) -> String {
        let result = NSMutableString(string: text)
        for edit in TextCleanup.edits(in: text as NSString, trimming: trimming, finalNewline: finalNewline) {
            result.replaceCharacters(in: edit.range, with: edit.inserted)
        }
        return result as String
    }

    @Test func trimmingDropsSpacesAndTabsBeforeEachLineEnd() {
        #expect(cleaned("a  \nb\t\n  c\n", finalNewline: false) == "a\nb\n  c\n")
    }

    @Test func trimmingKeepsWindowsLineEnds() {
        #expect(cleaned("a \r\nb", finalNewline: false) == "a\r\nb")
    }

    @Test func aFinalNewlineIsAddedOnce() {
        #expect(cleaned("x", trimming: false) == "x\n")
        #expect(cleaned("x\n", trimming: false) == "x\n")
    }

    @Test func aBlankLastLineIsTrimmedAwayInsteadOfGettingANewline() {
        #expect(cleaned("a\n  ") == "a\n")
    }

    @Test func anEmptyFileStaysEmpty() {
        #expect(TextCleanup.edits(in: "", trimming: true, finalNewline: true).isEmpty)
        #expect(cleaned("   ") == "")
    }

    @Test func aSecondPassChangesNothing() {
        let once = cleaned("a  \nb\t\nc")
        #expect(TextCleanup.edits(in: once as NSString, trimming: true, finalNewline: true).isEmpty)
    }

    @Test func editsComeLastFirstSoEachRangeStaysValid() {
        let locations = TextCleanup.edits(in: "a \nb \nc", trimming: true, finalNewline: true).map(\.range.location)
        #expect(locations == locations.sorted(by: >))
    }
}
