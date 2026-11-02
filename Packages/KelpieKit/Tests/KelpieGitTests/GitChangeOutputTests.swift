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
