import Foundation
import KelpieCore
@testable import KelpieEditor
import Testing

private let patch = "@@ -1,2 +1,2 @@\n-let a = 1\n+var a = 1\n let b = 2\n"

struct DiffColoursTests {
    private func document(_ patch: String) throws -> DiffDocument {
        try DiffDocument(hunks: PatchParser.hunks(patch))
    }

    @Test func rowsCarryBothNumbersUnderAHeaderPerHunk() throws {
        let document = try document(patch)
        #expect(document.rows.map(\.kind) == [.header, .removed, .added, .context])
        #expect(document.rows.map { [$0.oldNumber, $0.newNumber] } == [[nil, nil], [1, nil], [nil, 1], [2, 2]])
        #expect(document.text == "@@ -1,2 +1,2 @@\nlet a = 1\nvar a = 1\nlet b = 2\n")
        #expect(document.starts == [0, 16, 26, 36])
    }

    /// A removed line only exists in the old file and an added one in the new, so each takes its colours from its own side.
    @Test func eachRowTakesTheColoursOfItsLineInItsFile() throws {
        let old = [Highlight(range: NSRange(location: 0, length: 3), kind: .keyword)]
        let new = [
            Highlight(range: NSRange(location: 0, length: 3), kind: .keyword),
            Highlight(range: NSRange(location: 8, length: 1), kind: .number),
            Highlight(range: NSRange(location: 10, length: 3), kind: .keyword),
        ]
        let colours = try DiffColours.highlights(
            for: document(patch),
            old: old,
            oldText: "let a = 1\nlet b = 2\n",
            new: new,
            newText: "var a = 1\nlet b = 2\n",
        )
        #expect(colours == [
            Highlight(range: NSRange(location: 16, length: 3), kind: .keyword),
            Highlight(range: NSRange(location: 26, length: 3), kind: .keyword),
            Highlight(range: NSRange(location: 34, length: 1), kind: .number),
            Highlight(range: NSRange(location: 36, length: 3), kind: .keyword),
        ])
    }

    @Test func aCommentOverSeveralLinesIsCutAtEachRow() throws {
        let comment = [Highlight(range: NSRange(location: 0, length: 9), kind: .comment)]
        let colours = try DiffColours.highlights(
            for: document("@@ -1,2 +0,0 @@\n-/* a\n-b */\n"),
            old: comment,
            oldText: "/* a\nb */\n",
            new: [],
            newText: nil,
        )
        #expect(colours == [
            Highlight(range: NSRange(location: 16, length: 4), kind: .comment),
            Highlight(range: NSRange(location: 21, length: 4), kind: .comment),
        ])
    }

    /// git drops the carriage return of a Windows line, which the file still holds.
    @Test func aColourPastTheEndOfTheRowIsCut() throws {
        let colours = try DiffColours.highlights(
            for: document("@@ -0,0 +1 @@\n+x\n"),
            old: [],
            oldText: nil,
            new: [Highlight(range: NSRange(location: 0, length: 2), kind: .string)],
            newText: "x\r\n",
        )
        #expect(colours == [Highlight(range: NSRange(location: 16, length: 1), kind: .string)])
    }
}
