import Foundation
@testable import KelpieEditor
import Testing

/// Trailing whitespace is what a review hides, so only spaces and tabs after the last other character of a line count.
struct InvisiblesTests {
    private func offsets(_ text: String, trailing: Bool, range: NSRange? = nil) -> [Int] {
        let string = text as NSString
        return Invisibles.offsets(in: string, range: range ?? NSRange(location: 0, length: string.length), trailingOnly: trailing)
    }

    @Test func allMarksEverySpaceAndTabButNotTheNewline() {
        #expect(offsets("a b\t \n", trailing: false) == [1, 3, 4])
    }

    @Test func trailingMarksOnlyWhatFollowsTheLastOtherCharacterOfEachLine() {
        #expect(offsets("a b\t \n  c \n", trailing: true) == [3, 4, 9])
    }

    @Test func aLineOfOnlyWhitespaceIsTrailingWhole() {
        #expect(offsets("x\n  \t\ny", trailing: true) == [2, 3, 4])
    }

    @Test func aLastLineWithoutANewlineStillEndsAtTheText() {
        #expect(offsets("a  ", trailing: true) == [1, 2])
    }

    @Test func onlyTheAskedRangeIsMarkedButTrailingLooksAtWholeLines() {
        let text = "a b \nc d \n"
        #expect(offsets(text, trailing: false, range: NSRange(location: 5, length: 5)) == [6, 8])
        #expect(offsets(text, trailing: true, range: NSRange(location: 0, length: 3)) == [])
    }
}
