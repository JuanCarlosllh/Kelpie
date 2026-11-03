import Foundation
import KelpieCore
@testable import KelpieEditor
import Testing

private let patch = "@@ -1,2 +1,2 @@\n-let a = 1\n+var a = 1\n let b = 2\n"

struct DiffColoursTests {
    private func document(_ patch: String) throws -> DiffDocument {
        let change = FileChange(path: "a.swift", previousPath: nil, status: .modified, additions: 1, deletions: 1)
        return try DiffDocument(files: [FileDiff(change: change, body: .hunks(PatchParser.hunks(patch)), oldText: nil, newText: nil)], more: 0)
    }

    private func colours(_ document: DiffDocument, old: [Highlight], oldText: String?, new: [Highlight], newText: String?) -> [Highlight] {
        DiffColours.highlights(
            for: document,
            file: 0,
            old: DiffColours.ColouredText(highlights: old, text: oldText),
            new: DiffColours.ColouredText(highlights: new, text: newText),
        )
    }

    @Test func rowsCarryBothNumbersUnderAHeaderPerHunk() throws {
        let document = try document(patch)
        #expect(document.rows.map(\.kind) == [.file, .header, .removed, .added, .context])
        #expect(document.rows.map { [$0.oldNumber, $0.newNumber] } == [[nil, nil], [nil, nil], [1, nil], [nil, 1], [2, 2]])
        #expect(document.text == "M  a.swift  +1 −1\n@@ -1,2 +1,2 @@\nlet a = 1\nvar a = 1\nlet b = 2\n")
        #expect(document.starts == [0, 18, 34, 44, 54])
    }

    /// The old side of a split review numbers its context lines by the old file, so they take the old file's colours.
    @Test func aContextRowOfTheOldSideTakesTheOldColours() throws {
        let change = FileChange(path: "a.swift", previousPath: nil, status: .modified, additions: 1, deletions: 0)
        let file = try FileDiff(change: change, body: .hunks(PatchParser.hunks("@@ -1 +1,2 @@\n+let n = 0\n let b = 2\n")), oldText: nil, newText: nil)
        let old = DiffDocuments(files: [file], more: 0).old
        let keyword = [Highlight(range: NSRange(location: 0, length: 3), kind: .keyword)]
        let number = [Highlight(range: NSRange(location: 18, length: 1), kind: .number)]

        let colours = colours(old, old: keyword, oldText: "let b = 2\n", new: number, newText: "let n = 0\nlet b = 2\n")

        #expect(old.rows.map(\.kind) == [.file, .header, .filler, .context])
        #expect(colours == [Highlight(range: NSRange(location: old.starts[3], length: 3), kind: .keyword)])
    }

    /// A removed line only exists in the old file and an added one in the new, so each takes its colours from its own side.
    @Test func eachRowTakesTheColoursOfItsLineInItsFile() throws {
        let document = try document(patch)
        let old = [Highlight(range: NSRange(location: 0, length: 3), kind: .keyword)]
        let new = [
            Highlight(range: NSRange(location: 0, length: 3), kind: .keyword),
            Highlight(range: NSRange(location: 8, length: 1), kind: .number),
            Highlight(range: NSRange(location: 10, length: 3), kind: .keyword),
        ]
        let colours = colours(document, old: old, oldText: "let a = 1\nlet b = 2\n", new: new, newText: "var a = 1\nlet b = 2\n")
        #expect(colours == [
            Highlight(range: NSRange(location: document.starts[2], length: 3), kind: .keyword),
            Highlight(range: NSRange(location: document.starts[3], length: 3), kind: .keyword),
            Highlight(range: NSRange(location: document.starts[3] + 8, length: 1), kind: .number),
            Highlight(range: NSRange(location: document.starts[4], length: 3), kind: .keyword),
        ])
    }

    @Test func aCommentOverSeveralLinesIsCutAtEachRow() throws {
        let document = try document("@@ -1,2 +0,0 @@\n-/* a\n-b */\n")
        let comment = [Highlight(range: NSRange(location: 0, length: 9), kind: .comment)]
        let colours = colours(document, old: comment, oldText: "/* a\nb */\n", new: [], newText: nil)
        #expect(colours == [
            Highlight(range: NSRange(location: document.starts[2], length: 4), kind: .comment),
            Highlight(range: NSRange(location: document.starts[3], length: 4), kind: .comment),
        ])
    }

    /// git drops the carriage return of a Windows line, which the file still holds.
    @Test func aColourPastTheEndOfTheRowIsCut() throws {
        let document = try document("@@ -0,0 +1 @@\n+x\n")
        let colours = colours(document, old: [], oldText: nil, new: [Highlight(range: NSRange(location: 0, length: 2), kind: .string)], newText: "x\r\n")
        #expect(colours == [Highlight(range: NSRange(location: document.starts[2], length: 1), kind: .string)])
    }
}
