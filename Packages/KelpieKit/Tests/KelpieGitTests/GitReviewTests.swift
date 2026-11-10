import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitReviewTests {
    private let fixture: GitFixture
    private let git: GitChanges

    init() throws {
        fixture = try GitFixture()
        git = fixture.changes
    }

    private func review(_ scope: DiffScope, in repo: String, with reader: GitChanges? = nil) async throws -> ScopeReview {
        try await (reader ?? git).review(of: DiffTarget(root: repo, scope: scope))
    }

    private func file(_ path: String, in review: ScopeReview) throws -> FileDiff {
        try #require(review.files.first { $0.change.path == path })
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

    @Test func aCommitReviewShowsEveryKindOfChangeInPathOrder() async throws {
        let repo = try fixture.repository()
        try fixture.write("keep\n", to: "gone.txt", in: repo)
        try fixture.write("1\n2\n3\n4\n5\n6\n", to: "moved.txt", in: repo)
        try fixture.write("echo\n", to: "tool.sh", in: repo)
        try fixture.run("add", "-A", in: repo)
        try fixture.run("commit", "-q", "-m", "setup", in: repo)
        try fixture.write("one\nTWO\n", to: "a.txt", in: repo)
        try fixture.write("new\n", to: "added.txt", in: repo)
        try fixture.write(Data([0, 1, 2, 3]), to: "blob.bin", in: repo)
        try fixture.run("rm", "-q", "gone.txt", in: repo)
        try fixture.run("mv", "moved.txt", "renamed.txt", in: repo)
        try fixture.write("1\n2\n3\n4\n5\n6\n7\n", to: "renamed.txt", in: repo)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: "\(repo)/tool.sh")
        try fixture.run("add", "-A", in: repo)
        try fixture.run("commit", "-q", "-m", "everything", in: repo)
        let hash = try fixture.run("rev-parse", "HEAD", in: repo)

        let review = try await review(.commit(hash), in: repo)

        #expect(review.files.map(\.change.path) == ["a.txt", "added.txt", "blob.bin", "gone.txt", "renamed.txt", "tool.sh"])
        #expect(review.files.map(\.change.status) == [.modified, .added, .added, .deleted, .renamed, .modified])
        #expect(review.more == 0)
        let modified = try file("a.txt", in: review)
        #expect(lines(of: modified.body) == [" one", "-two", "+TWO"])
        #expect(modified.oldText == "one\ntwo\n")
        #expect(modified.newText == "one\nTWO\n")
        #expect(try file("added.txt", in: review).newText == "new\n")
        #expect(try file("blob.bin", in: review).body == .binary)
        #expect(try file("gone.txt", in: review).oldText == "keep\n")
        #expect(try file("renamed.txt", in: review).change.previousPath == "moved.txt")
        #expect(try lines(of: file("renamed.txt", in: review).body).last == "+7")
        #expect(try file("tool.sh", in: review).body == .noTextChanges)
    }

    @Test func aCommitThatLeftTheBranchIsRefused() async throws {
        let repo = try fixture.repository()
        try fixture.commit("b\n", to: "b.txt", in: repo)
        let hash = try fixture.run("rev-parse", "HEAD", in: repo)
        try fixture.run("reset", "-q", "--hard", "HEAD~1", in: repo)

        await #expect(throws: ChangeError.notOnBranch) { try await review(.commit(hash), in: repo) }
    }

    @Test func theBranchReviewCoversItsCommitsAndTheUncommittedEdits() async throws {
        let repo = try fixture.repository()
        try fixture.commit("b\n", to: "b.txt", in: repo)
        try fixture.commit("c\n", to: "c.txt", in: repo)
        try fixture.write("b\nmore\n", to: "b.txt", in: repo)

        let branch = try await review(.branch, in: repo)
        let uncommitted = try await review(.uncommitted, in: repo)

        #expect(branch.files.map(\.change.path) == ["b.txt", "c.txt"])
        #expect(try lines(of: file("b.txt", in: branch).body) == ["+b", "+more"])
        #expect(uncommitted.files.map(\.change.path) == ["b.txt"])
        #expect(try lines(of: file("b.txt", in: uncommitted).body) == [" b", "+more"])
    }

    /// The untracked file joins the diff through the private copy only, so the agent's next `git add` sees the index it left.
    @Test func untrackedFilesShowAsUntrackedAndTheRealIndexStaysAsItWas() async throws {
        let repo = try fixture.repository()
        try fixture.write("one\nTWO\n", to: "a.txt", in: repo)
        try fixture.write("x\ny\n", to: "notes/new.txt", in: repo)
        let index = "\(repo)/.git/index"
        let bytes = try Data(contentsOf: URL(fileURLWithPath: index))
        let date = try FileManager.default.attributesOfItem(atPath: index)[.modificationDate] as? Date

        let review = try await review(.uncommitted, in: repo)

        let added = try file("notes/new.txt", in: review)
        #expect(added.change == FileChange(path: "notes/new.txt", previousPath: nil, status: .untracked, additions: 2, deletions: 0))
        #expect(lines(of: added.body) == ["+x", "+y"])
        #expect(added.newText == "x\ny\n")
        #expect(try Data(contentsOf: URL(fileURLWithPath: index)) == bytes)
        #expect(try FileManager.default.attributesOfItem(atPath: index)[.modificationDate] as? Date == date)
        #expect(try fixture.run("status", "--porcelain", "--untracked-files=all", "--", "notes", in: repo) == "?? notes/new.txt")
    }

    @Test(arguments: [DiffScope.uncommitted, .branch])
    func theReviewListsFilesInTheSectionsOrderAndStatus(scope: DiffScope) async throws {
        let repo = try fixture.repository()
        try fixture.commit("b\n", to: "b.txt", in: repo)
        try fixture.write("one\nTWO\n", to: "a.txt", in: repo)
        try fixture.write("z\n", to: "Zeta.txt", in: repo)
        try fixture.write("m\n", to: "m/new.txt", in: repo)

        let review = try await review(scope, in: repo)
        let changes = try await git.changes(in: repo)

        let section = scope == .branch ? changes.branchFiles : changes.uncommitted
        #expect(review.files.map(\.change) == section)
    }

    /// git prints a file that became a link as a deletion and a creation: two patches for one record.
    @Test func aFileReplacedByALinkShowsBothSidesAndTheNextFileKeepsItsOwnPatch() async throws {
        let repo = try fixture.repository()
        try fixture.commit("one\ntwo\n", to: "a.md", in: repo)
        try fixture.commit("b\n", to: "b.md", in: repo)
        try FileManager.default.removeItem(atPath: "\(repo)/a.md")
        try FileManager.default.createSymbolicLink(atPath: "\(repo)/a.md", withDestinationPath: "b.md")
        try fixture.write("b\nmore\n", to: "b.md", in: repo)

        let review = try await review(.uncommitted, in: repo)

        #expect(try lines(of: file("a.md", in: review).body) == ["-one", "-two", "+b.md"])
        #expect(try lines(of: file("b.md", in: review).body) == [" b", "+more"])
    }

    /// Without an index file, a review reads against an empty one of its own, and never creates the real one.
    @Test func aRepositoryWithoutAnIndexStillShowsItsUntrackedFiles() async throws {
        let repo = try fixture.repository()
        try FileManager.default.removeItem(atPath: "\(repo)/.git/index")
        try fixture.write("x\n", to: "new.txt", in: repo)

        let review = try await review(.uncommitted, in: repo)

        #expect(try lines(of: file("new.txt", in: review).body) == ["+x"])
        #expect(!FileManager.default.fileExists(atPath: "\(repo)/.git/index"))
    }

    @Test func aConflictedFileShowsAsConflictedWithItsMarkers() async throws {
        let repo = try fixture.repository()
        try fixture.commit("one\nfeature\n", to: "a.txt", in: repo)
        try fixture.run("switch", "-q", "main", in: repo)
        try fixture.commit("one\nmain\n", to: "a.txt", in: repo)
        try fixture.run("switch", "-q", "feature", in: repo)
        #expect(throws: RepositorySetupFailure.self) { try fixture.run("merge", "-q", "main", in: repo) }

        let review = try await review(.uncommitted, in: repo)

        let conflicted = try file("a.txt", in: review)
        #expect(conflicted.change.status == .conflicted)
        #expect(lines(of: conflicted.body).contains("+<<<<<<< HEAD"))
    }

    /// The budget keeps a large review's memory bounded without dropping the small files after a big one.
    @Test func filesOverTheBudgetAreLeftOutAndAHugeSideIsTooLarge() async throws {
        let repo = try fixture.repository()
        let mib = 1 << 20
        try fixture.write(Data(repeating: 0x61, count: 9 * mib), to: "a-huge.txt", in: repo)
        let line = String(repeating: "x", count: 1023) + "\n"
        try fixture.write(String(repeating: line, count: 5 * 1024), to: "b-big.txt", in: repo)
        try fixture.write(String(repeating: line, count: 4 * 1024), to: "c-big.txt", in: repo)
        try fixture.write("d\n", to: "d-small.txt", in: repo)

        let review = try await review(.uncommitted, in: repo)

        #expect(try file("a-huge.txt", in: review).body == .tooLarge)
        #expect(try lines(of: file("b-big.txt", in: review).body).count == 5 * 1024)
        #expect(try file("c-big.txt", in: review).body == .leftOut)
        #expect(try lines(of: file("d-small.txt", in: review).body) == ["+d"])
    }

    @Test func filesPastTheLimitAreCountedWithoutRows() async throws {
        let repo = try fixture.repository()
        for index in 0 ..< ReviewBudget.files + 2 {
            try fixture.write("\(index)\n", to: "many/\(index).txt", in: repo)
        }

        let review = try await review(.uncommitted, in: repo)

        #expect(review.files.count == ReviewBudget.files)
        #expect(review.more == 2)
    }

    /// One process per file would make a large review slow, so its count must not grow with the files.
    @Test func aReviewRunsAsManyGitProcessesForFiftyFilesAsForTwo() async throws {
        func processes(files: Int) async throws -> Int {
            let fixture = try GitFixture()
            let repo = try fixture.repository()
            for index in 0 ..< files {
                try fixture.commit("\(index)\n", to: "tracked/\(index).txt", in: repo)
                try fixture.write("\(index)\nedited\n", to: "tracked/\(index).txt", in: repo)
                try fixture.write("\(index)\n", to: "untracked/\(index).txt", in: repo)
            }
            let trace = "\(fixture.folder)/trace.log"
            let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }.merging(["GIT_TRACE": trace]) { _, new in new }
            _ = try await review(.branch, in: repo, with: GitChanges { environment })
            let log = try String(contentsOfFile: trace, encoding: .utf8)
            return log.split(separator: "\n").count { $0.contains("trace: built-in: git ") }
        }

        let few = try await processes(files: 2)
        let many = try await processes(files: 50)

        #expect(few == many)
        #expect(few <= 12)
    }
}
