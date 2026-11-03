import Foundation
import KelpieCore
@testable import KelpieEditor
import Testing

struct DiffDocumentTests {
    private func change(_ path: String, _ status: ChangeStatus, _ counts: (Int, Int)?, from previous: String? = nil) -> FileChange {
        FileChange(path: path, previousPath: previous, status: status, additions: counts?.0, deletions: counts?.1)
    }

    private func hunks(_ patch: String) throws -> DiffBody {
        try .hunks(PatchParser.hunks(patch))
    }

    private var files: [FileDiff] {
        get throws {
            try [
                FileDiff(change: change("a.txt", .modified, (1, 1)), body: hunks("@@ -1 +1 @@\n-x\n+y\n"), oldText: "x\n", newText: "y\n"),
                FileDiff(change: change("blob.bin", .added, nil), body: .binary, oldText: nil, newText: nil),
                FileDiff(
                    change: change("new.txt", .renamed, (1, 0), from: "old.txt"),
                    body: hunks("@@ -1 +1,2 @@\n z\n+w\n"),
                    oldText: "z\n",
                    newText: "z\nw\n",
                ),
            ]
        }
    }

    /// The file rows hold the paths as text, so find and copy cover them.
    @Test func eachFileStartsWithItsRowThenItsHunksOrANote() throws {
        let document = try DiffDocument(files: files, more: 0)

        #expect(document.rows.map(\.kind) == [.file, .header, .removed, .added, .file, .note, .file, .header, .context, .added])
        #expect(document.rows.map(\.file) == [0, 0, 0, 0, 1, 1, 2, 2, 2, 2])
        #expect(document.fileRows == [0, 4, 6])
        #expect(document.paths == ["a.txt", "blob.bin", "new.txt"])
        #expect(document.rows[0].text == "M  a.txt  +1 −1")
        #expect(document.rows[4].text == "A  blob.bin")
        #expect(document.rows[5].text == "Binary file, not shown.")
        #expect(document.rows[6].text == "R  old.txt to new.txt  +1 −0")
        #expect(document.rows.filter { $0.kind == .file || $0.kind == .note }.allSatisfy { $0.oldNumber == nil && $0.newNumber == nil })
    }

    /// A run still reads as git printed it, and each line of a pair knows its changed words.
    @Test func theRowsOfAPairCarryTheirChangedWordsInGitsOrder() throws {
        let body = try hunks("@@ -1,2 +1,2 @@\n-let a = 1\n-let b = 2\n+var a = 1\n+var b = 2\n")
        let document = DiffDocument(files: [FileDiff(change: change("a.swift", .modified, (2, 2)), body: body, oldText: nil, newText: nil)], more: 0)

        #expect(document.rows.map(\.kind) == [.file, .header, .removed, .removed, .added, .added])
        #expect(document.rows.dropFirst(2).map(\.text) == ["let a = 1", "let b = 2", "var a = 1", "var b = 2"])
        #expect(document.rows[2].words == [NSRange(location: 0, length: 3)])
        #expect(document.rows[5].words == [NSRange(location: 0, length: 3)])
        #expect(document.rows[1].words.isEmpty)
    }

    @Test func anOffsetBelongsToTheFileWhoseRowsHoldIt() throws {
        let document = try DiffDocument(files: files, more: 0)

        #expect(document.file(at: 0) == 0)
        #expect(document.file(at: document.starts[3]) == 0)
        #expect(document.file(at: document.starts[5] + 2) == 1)
        #expect(document.file(at: (document.text as NSString).length - 1) == 2)
    }

    @Test(arguments: [
        (DiffBody.tooLarge, "Larger than 8 MiB, not shown."),
        (.notUTF8, "Not UTF-8 text, not shown."),
        (.noTextChanges, "No text changes."),
        (.leftOut, "Not loaded, the review is full. \(DiffDocument.showFile)"),
    ])
    func aFileWithoutHunksSaysWhy(body: DiffBody, note: String) {
        let document = DiffDocument(files: [FileDiff(change: change("a.txt", .modified, (1, 1)), body: body, oldText: nil, newText: nil)], more: 0)
        #expect(document.rows.map(\.text) == ["M  a.txt  +1 −1", note])
    }

    @Test func filesPastTheLimitEndTheReviewWithACount() throws {
        let document = try DiffDocument(files: files, more: 2)

        #expect(document.rows.last?.kind == .note)
        #expect(document.rows.last?.text == "2 more files not shown.")
        #expect(document.rows.last?.file == 2)
    }

    /// Each file colours on its own, so its colours land at its own rows and nowhere else.
    @Test func aFilesColoursLandAtItsOwnRows() throws {
        let document = try DiffDocument(files: files, more: 0)
        let keyword = [Highlight(range: NSRange(location: 0, length: 1), kind: .keyword)]

        let colours = DiffColours.highlights(
            for: document,
            file: 2,
            old: DiffColours.ColouredText(highlights: keyword, text: "z\n"),
            new: DiffColours.ColouredText(highlights: keyword, text: "z\nw\n"),
        )

        #expect(colours == [Highlight(range: NSRange(location: document.starts[8], length: 1), kind: .keyword)])
    }
}
