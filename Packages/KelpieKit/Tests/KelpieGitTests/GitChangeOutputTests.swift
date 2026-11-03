import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

/// `git diff --raw --numstat -z -M <base>` as git 2.54 printed it on 2026-11-02: every status entry, then every count in the same order.
private let diffOutput = ":000000 100644 0000000 8ba3a16 A\0added.txt\0"
    + ":100644 100644 88768ef 3e3315e M\0b.bin\0"
    + ":100644 000000 587be6b 0000000 D\0gone.txt\0"
    + ":100644 100644 de98044 7be73ce M\0keep.txt\0"
    + ":100644 100644 814f4a4 814f4a4 R100\0old.txt\0new name.txt\0"
    + "1\t0\tadded.txt\0-\t-\tb.bin\0" + "0\t1\tgone.txt\0" + "1\t1\tkeep.txt\0" + "0\t0\t\0old.txt\0new name.txt\0"

private let diffChanges = [
    FileChange(path: "added.txt", previousPath: nil, status: .added, additions: 1, deletions: 0),
    FileChange(path: "b.bin", previousPath: nil, status: .modified, additions: nil, deletions: nil),
    FileChange(path: "gone.txt", previousPath: nil, status: .deleted, additions: 0, deletions: 1),
    FileChange(path: "keep.txt", previousPath: nil, status: .modified, additions: 1, deletions: 1),
    FileChange(path: "new name.txt", previousPath: "old.txt", status: .renamed, additions: 0, deletions: 0),
]

private let merge = "73090ad814077e7038a215aff0e5fc9b8ed27316"
private let work = "1d1ee6860df7ea4a895057921c7768af1f1497e3"

/// `git log -z --raw --numstat -M --format=%x1e%H%x1f%an%x1f%at%x1f%P%x1f%s base..HEAD` after main was merged into the branch.
private let logOutput = "\u{1E}\(merge)\u{1F}T\u{1F}1793624759\u{1F}\(work) 16fac3b953182e4469bd5b4fc3b112235fdb6934\u{1F}merged\0"
    + "\u{1E}\(work)\u{1F}T\u{1F}1793624758\u{1F}37480a8bb69818960d2bfff8405bb4d08bb911f3\u{1F}all kinds\0\n" + diffOutput

struct GitChangeOutputTests {
    @Test func eachStatusEntryTakesTheCountsInTheSamePosition() {
        #expect(GitChangeOutput.diff(Data(diffOutput.utf8)) == diffChanges)
    }

    @Test func noChangesReadAsAnEmptyList() {
        #expect(GitChangeOutput.diff(Data()).isEmpty)
    }

    @Test func aTypeChangeReadsAsModifiedAndAnUnmergedPathAsConflicted() {
        let output = ":100644 120000 aaaaaaa bbbbbbb T\0link\0:100644 100644 ccccccc ddddddd U\0both.txt\0" + "1\t1\tlink\0" + "2\t0\tboth.txt\0"
        #expect(GitChangeOutput.diff(Data(output.utf8)).map(\.status) == [.modified, .conflicted])
    }

    @Test func aMergeCommitListsNoFilesAndAWorkCommitListsItsOwn() {
        let commits = GitChangeOutput.log(Data(logOutput.utf8))
        #expect(commits.map(\.hash) == [merge, work])
        #expect(commits[0].isMerge)
        #expect(commits[0].files.isEmpty)
        #expect(commits[1].subject == "all kinds")
        #expect(commits[1].author == "T")
        #expect(commits[1].date == Date(timeIntervalSince1970: 1_793_624_758))
        #expect(!commits[1].isMerge)
        #expect(commits[1].files == diffChanges)
    }

    @Test func aSubjectKeepsEveryCharacterAfterTheLastFieldSeparator() {
        let output = "\u{1E}\(work)\u{1F}Ana Pérez\u{1F}1793624758\u{1F}\(merge)\u{1F}fix: a \u{1F} b\0\n"
        #expect(GitChangeOutput.log(Data(output.utf8)).first?.subject == "fix: a \u{1F} b")
    }

    @Test func statusGivesTheHeadTheBranchTheUntrackedAndTheConflictedFiles() {
        let output = "# branch.oid \(merge)\0# branch.head feature\0"
            + "1 .M N... 100644 100644 100644 7be73ce 7be73ce keep.txt\0"
            + "2 R. N... 100644 100644 100644 814f4a4 814f4a4 R100 new name.txt\0old name.txt\0"
            + "u UU N... 100644 100644 100644 100644 a1 b2 c3 both sides.txt\0"
            + "? notes/new file.txt\0"
        let status = GitChangeOutput.status(Data(output.utf8))
        #expect(status.head == merge)
        #expect(status.branch == "feature")
        #expect(status.untracked == ["notes/new file.txt"])
        #expect(status.conflicted == ["both sides.txt"])
    }

    @Test func aDetachedHeadHasNoBranchAndAnUnbornHeadHasNoCommit() {
        let detached = GitChangeOutput.status(Data("# branch.oid \(merge)\0# branch.head (detached)\0".utf8))
        #expect(detached.head == merge)
        #expect(detached.branch == nil)
        let unborn = GitChangeOutput.status(Data("# branch.oid (initial)\0# branch.head main\0".utf8))
        #expect(unborn.head == nil)
        #expect(unborn.branch == "main")
    }
}

private let zero = String(repeating: "0", count: 40)
private let oldID = String(repeating: "a", count: 40)
private let newID = String(repeating: "b", count: 40)
private let movedID = String(repeating: "c", count: 40)

/// `git diff --raw -z -p --no-abbrev` as git 2.54 printed it on 2026-11-03: every record, a NUL, then one chunk per record in the same order.
private let reviewRecords = ":100644 100644 \(oldID) \(zero) M\0café.txt\0"
    + ":000000 100644 \(zero) \(newID) A\0blob.bin\0"
    + ":100644 100644 \(movedID) \(movedID) R100\0moved.txt\0new name.txt\0"
    + ":100644 100755 \(oldID) \(oldID) M\0tool.sh\0\0"
private let cafeChunk = "diff --git a/café.txt b/café.txt\nindex aaaaaaa..0000000 100644\n--- a/café.txt\n+++ b/café.txt\n@@ -1 +1,2 @@\n x\n+diff --git a b\n"
private let binaryChunk = "diff --git a/blob.bin b/blob.bin\nnew file mode 100644\nindex 0000000..bbbbbbb\nBinary files /dev/null and b/blob.bin differ\n"
private let renameChunk = "diff --git a/moved.txt b/new name.txt\nsimilarity index 100%\nrename from moved.txt\nrename to new name.txt\n"
private let modeChunk = "diff --git a/tool.sh b/tool.sh\nold mode 100644\nnew mode 100755\n"

struct GitReviewOutputTests {
    @Test func aListedChangeKeepsItsBlobIdsAndCounts() {
        let output = ":100644 100644 \(oldID) \(zero) M\0keep.txt\0:000000 100644 \(zero) \(newID) A\0added.txt\0"
            + ":100644 100644 \(movedID) \(movedID) R100\0old.txt\0new name.txt\0"
            + "1\t1\tkeep.txt\0" + "2\t0\tadded.txt\0" + "0\t0\t\0old.txt\0new name.txt\0"
        #expect(GitChangeOutput.listed(Data(output.utf8)) == [
            ListedChange(change: FileChange(path: "keep.txt", previousPath: nil, status: .modified, additions: 1, deletions: 1), oldBlob: oldID, newBlob: nil),
            ListedChange(change: FileChange(path: "added.txt", previousPath: nil, status: .added, additions: 2, deletions: 0), oldBlob: nil, newBlob: newID),
            ListedChange(
                change: FileChange(path: "new name.txt", previousPath: "old.txt", status: .renamed, additions: 0, deletions: 0),
                oldBlob: movedID,
                newBlob: movedID,
            ),
        ])
    }

    /// A content line can hold `diff --git` too, but only a header starts a line with it.
    @Test func eachRecordTakesTheChunkInTheSamePosition() throws {
        let output = reviewRecords + cafeChunk + binaryChunk + renameChunk + modeChunk
        let pairs = try #require(GitChangeOutput.review(Data(output.utf8)))
        #expect(pairs.map(\.record.change.path) == ["café.txt", "blob.bin", "new name.txt", "tool.sh"])
        #expect(pairs.map { String(bytes: $0.chunk, encoding: .utf8) } == [cafeChunk, binaryChunk, renameChunk, modeChunk])
        #expect(pairs[2].record.change.previousPath == "moved.txt")
    }

    /// Chunks split on bytes, so a file that is not UTF-8 keeps to its own chunk.
    @Test func aChunkThatIsNotUTF8LeavesTheOthersIntact() throws {
        var output = Data((":100644 100644 \(oldID) \(zero) M\0latin.txt\0" + ":100644 100644 \(oldID) \(zero) M\0b.txt\0\0").utf8)
        output.append(Data("diff --git a/latin.txt b/latin.txt\n@@ -1 +1 @@\n-caf".utf8) + Data([0xE9, 0x0A]) + Data("+cafe\n".utf8))
        output.append(Data("diff --git a/b.txt b/b.txt\n@@ -1 +1 @@\n-x\n+y\n".utf8))
        let pairs = try #require(GitChangeOutput.review(output))
        #expect(String(bytes: pairs[0].chunk, encoding: .utf8) == nil)
        #expect(String(bytes: pairs[1].chunk, encoding: .utf8) == "diff --git a/b.txt b/b.txt\n@@ -1 +1 @@\n-x\n+y\n")
    }

    @Test func recordsAndChunksThatDoNotPairReadAsNothing() {
        #expect(GitChangeOutput.review(Data((reviewRecords + cafeChunk).utf8)) == nil)
    }

    @Test func anEmptyReviewReadsAsNoPairs() throws {
        #expect(try #require(GitChangeOutput.review(Data())).isEmpty)
    }

    @Test func batchCheckGivesTheSizeOfEachBlobItFound() {
        let output = "\(oldID) blob 34\n\(zero) missing\n\(newID) blob 0\n"
        #expect(GitChangeOutput.sizes(Data(output.utf8)) == [oldID: 34, newID: 0])
    }

    /// A blob may hold newlines and NULs, so only its size says where it ends.
    @Test func batchGivesTheBytesOfEachBlobItFound() {
        var output = Data("\(oldID) blob 5\n".utf8) + Data([0x61, 0x0A, 0x00, 0x0A, 0x62]) + Data("\n".utf8)
        output.append(Data("\(zero) missing\n\(newID) blob 3\nend\n".utf8))
        #expect(GitChangeOutput.blobs(output) == [oldID: Data([0x61, 0x0A, 0x00, 0x0A, 0x62]), newID: Data("end".utf8)])
    }
}
