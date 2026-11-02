import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitFileDiffTests {
    private let fixture: GitFixture
    private let git: GitChanges

    init() throws {
        fixture = try GitFixture()
        git = fixture.changes
    }

    private func diff(_ path: String, _ scope: DiffScope, in repo: String) async throws -> FileDiff {
        try await git.diff(of: DiffTarget(root: repo, path: path, scope: scope))
    }

    private func lines(of body: DiffBody) -> [String] {
        guard case let .hunks(hunks) = body else { return [] }
        return hunks.flatMap(\.lines).map { line in
            switch line.kind {
            case .added: "+\(line.text)"
            case .removed: "-\(line.text)"
            case .context: " \(line.text)"
            }
        }
    }

    @Test func aModifiedFileGivesItsHunksAndBothTextsForColouring() async throws {
        let repo = try fixture.repository()
        try fixture.write("one\nTWO\n", to: "a.txt", in: repo)

        let diff = try await diff("a.txt", .uncommitted, in: repo)

        #expect(diff.change == FileChange(path: "a.txt", previousPath: nil, status: .modified, additions: 1, deletions: 1))
        #expect(lines(of: diff.body) == [" one", "-two", "+TWO"])
        #expect(diff.oldText == "one\ntwo\n")
        #expect(diff.newText == "one\nTWO\n")
    }

    @Test func anUntrackedFileShowsAsAllAdded() async throws {
        let repo = try fixture.repository()
        try fixture.write("x\ny\n", to: "notes/new.txt", in: repo)

        let diff = try await diff("notes/new.txt", .uncommitted, in: repo)

        #expect(diff.change == FileChange(path: "notes/new.txt", previousPath: nil, status: .untracked, additions: 2, deletions: 0))
        #expect(lines(of: diff.body) == ["+x", "+y"])
        #expect(diff.oldText == nil)
        #expect(diff.newText == "x\ny\n")
    }

    @Test func theBranchScopeComparesWithWhereTheBranchLeftMain() async throws {
        let repo = try fixture.repository()
        try fixture.commit("b\n", to: "b.txt", in: repo)
        try fixture.write("b\nc\n", to: "b.txt", in: repo)

        let branch = try await diff("b.txt", .branch, in: repo)
        let uncommitted = try await diff("b.txt", .uncommitted, in: repo)

        #expect(branch.change.status == .added)
        #expect(lines(of: branch.body) == ["+b", "+c"])
        #expect(branch.oldText == nil)
        #expect(lines(of: uncommitted.body) == [" b", "+c"])
    }

    @Test func aCommitShowsItsRenameAgainstItsParent() async throws {
        let repo = try fixture.repository()
        try fixture.run("mv", "a.txt", "renamed.txt", in: repo)
        try fixture.write("one\ntwo\nthree\n", to: "renamed.txt", in: repo)
        try fixture.run("commit", "-q", "-am", "rename", in: repo)
        let hash = try fixture.run("rev-parse", "HEAD", in: repo)

        let diff = try await diff("renamed.txt", .commit(hash), in: repo)

        #expect(diff.change.status == .renamed)
        #expect(diff.change.previousPath == "a.txt")
        #expect(lines(of: diff.body) == [" one", " two", "+three"])
        #expect(diff.oldText == "one\ntwo\n")
        #expect(diff.newText == "one\ntwo\nthree\n")
    }

    @Test func aDeletedFileHasNoNewText() async throws {
        let repo = try fixture.repository()
        try FileManager.default.removeItem(atPath: "\(repo)/a.txt")

        let diff = try await diff("a.txt", .uncommitted, in: repo)

        #expect(diff.change.status == .deleted)
        #expect(lines(of: diff.body) == ["-one", "-two"])
        #expect(diff.oldText == "one\ntwo\n")
        #expect(diff.newText == nil)
    }

    @Test func aBinaryFileIsNamedNotDrawn() async throws {
        let repo = try fixture.repository()
        try fixture.write(Data([0x00, 0x01, 0x02, 0x0A]), to: "blob.bin", in: repo)

        let diff = try await diff("blob.bin", .uncommitted, in: repo)

        #expect(diff.body == .binary)
        #expect(diff.newText == nil)
    }

    @Test func aLatin1FileIsNamedNotDrawn() async throws {
        let repo = try fixture.repository()
        try fixture.write(Data([0x63, 0x61, 0x66, 0xE9, 0x0A]), to: "latin.txt", in: repo)

        let diff = try await diff("latin.txt", .uncommitted, in: repo)

        #expect(diff.body == .notUTF8)
    }

    @Test func aFileOverTheEditorsLimitIsNamedNotRead() async throws {
        let repo = try fixture.repository()
        let line = String(repeating: "x", count: 99) + "\n"
        try fixture.write(String(repeating: line, count: (GitChanges.fileLimit / 100) + 1), to: "big.txt", in: repo)

        let diff = try await diff("big.txt", .uncommitted, in: repo)

        #expect(diff.body == .tooLarge)
        #expect(diff.newText == nil)
    }

    @Test func aCommitThatAnAmendRemovedIsNoLongerOnTheBranch() async throws {
        let repo = try fixture.repository()
        try fixture.commit("b\n", to: "b.txt", in: repo)
        let amended = try fixture.run("rev-parse", "HEAD", in: repo)
        try fixture.run("commit", "-q", "--amend", "-m", "reworded", in: repo)

        await #expect(throws: ChangeError.notOnBranch) { try await diff("b.txt", .commit(amended), in: repo) }
    }

    /// Only a hash reaches git as a revision, so a value from the socket cannot become an option.
    @Test func aCommitThatIsNotAHashIsRefused() async throws {
        let repo = try fixture.repository()

        await #expect(throws: ChangeError.notOnBranch) { try await diff("a.txt", .commit("--output=/tmp/x"), in: repo) }
    }

    @Test func aFileWithoutChangesInItsScopeSaysSo() async throws {
        let repo = try fixture.repository()

        let diff = try await diff("a.txt", .uncommitted, in: repo)

        #expect(diff.body == .noTextChanges)
    }
}
