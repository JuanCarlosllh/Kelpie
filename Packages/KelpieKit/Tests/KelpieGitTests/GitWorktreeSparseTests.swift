import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitWorktreeSparseTests {
    private let fixture: GitFixture
    private let git: GitWorktrees
    private let repo: String
    private let path: String

    /// `feature` holds `a.txt`, `src/e.txt`, `src/my app/b.txt`, `src/lib/c.txt` and `docs/d.txt`.
    init() throws {
        fixture = try GitFixture()
        let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }
        git = GitWorktrees { environment }
        repo = try fixture.repository()
        path = "\(fixture.folder)/workspaces/app/x"
        for file in ["src/e.txt", "src/my app/b.txt", "src/lib/c.txt", "docs/d.txt"] {
            try fixture.commit(file, to: file, in: repo)
        }
    }

    private func files(in folder: String) throws -> Set<String> {
        let enumerator = try #require(FileManager.default.enumerator(atPath: folder))
        return Set(enumerator.compactMap { $0 as? String }.filter { !$0.hasPrefix(".git") && $0.hasSuffix(".txt") })
    }

    @Test func aSparseWorktreeHoldsOnlyItsFoldersAndTheRootFiles() async throws {
        try await git.add(at: path, start: .newBranch("x", base: "feature"), checkout: .sparse(["src/my app"]), in: repo)

        #expect(try files(in: path) == ["a.txt", "src/e.txt", "src/my app/b.txt"])
        #expect(try fixture.run("status", "--porcelain", in: path).isEmpty)
        #expect(try files(in: repo) == ["a.txt", "src/e.txt", "src/my app/b.txt", "src/lib/c.txt", "docs/d.txt"])
        #expect(try fixture.run("status", "--porcelain", in: repo).isEmpty)
    }

    @Test func anExistingLocalBranchCanBeSparse() async throws {
        try fixture.run("branch", "topic", "feature", in: repo)

        try await git.add(at: path, start: .existing("topic"), checkout: .sparse(["docs"]), in: repo)

        #expect(try files(in: path) == ["a.txt", "docs/d.txt"])
        #expect(try fixture.run("symbolic-ref", "HEAD", in: path) == "refs/heads/topic")
    }

    @Test func anOriginBranchCanBeSparse() async throws {
        let origin = "\(fixture.folder)/origin.git"
        try fixture.run("init", "-q", "--bare", origin, in: fixture.folder)
        try fixture.run("remote", "add", "origin", origin, in: repo)
        try fixture.run("push", "-q", "origin", "feature:shared", in: repo)

        try await git.add(at: path, start: .existing("origin/shared"), checkout: .sparse(["src/lib"]), in: repo)

        #expect(try files(in: path) == ["a.txt", "src/e.txt", "src/lib/c.txt"])
        #expect(try fixture.run("rev-parse", "--abbrev-ref", "shared@{upstream}", in: repo) == "origin/shared")
    }

    // Catches: the folders checked against the default base instead of the branch that is opened
    @Test func aFolderMissingFromAnExistingBranchFailsBeforeAnyFolderIsMade() async throws {
        try fixture.run("branch", "topic", "main", in: repo)

        await #expect(throws: WorktreeError.unknownFolder("docs")) {
            try await git.add(at: path, start: .existing("topic"), checkout: .sparse(["docs"]), in: repo)
        }

        #expect(!FileManager.default.fileExists(atPath: path))
    }

    // Catches: sparse settings written to the shared config, so the next worktree is sparse too
    @Test func aWorktreeAddedAfterASparseOneIsFull() async throws {
        try await git.add(at: path, start: .newBranch("x", base: "feature"), checkout: .sparse(["docs"]), in: repo)

        let full = "\(fixture.folder)/workspaces/app/y"
        try await git.add(at: full, start: .newBranch("y", base: "feature"), in: repo)

        #expect(try files(in: full) == ["a.txt", "src/e.txt", "src/my app/b.txt", "src/lib/c.txt", "docs/d.txt"])
    }

    @Test func theListReportsTheFoldersOfASparseWorktreeOnly() async throws {
        try await git.add(at: path, start: .newBranch("x", base: "feature"), checkout: .sparse(["src/my app", "docs"]), in: repo)
        try await git.add(at: "\(fixture.folder)/workspaces/app/y", start: .newBranch("y", base: "feature"), in: repo)

        let folders = try await git.list(in: repo).map(\.sparseFolders)

        #expect(folders == [nil, ["docs", "src/my app"], nil])
    }

    @Test(arguments: [
        ("", ["docs", "src"]),
        ("src", ["src/lib", "src/my app"]),
        ("src/", ["src/lib", "src/my app"]),
        ("src/lib", []),
        ("nope", []),
    ])
    func foldersAreListedOneLevelAtATime(parent: String, folders: [String]) async throws {
        #expect(try await git.folders(of: "feature", under: parent, in: repo) == folders)
    }

    // Catches: suggestions read from the checked-out tree instead of the Start from branch
    @Test func foldersFollowTheBaseNotTheCheckout() async throws {
        #expect(try await git.folders(of: "main", under: "", in: repo) == [])
        #expect(try await git.folders(of: "origin/main", under: "", in: repo) == [])
    }

    @Test(arguments: ["nope", "src/nope", "a.txt"])
    func aFolderMissingFromTheBaseFailsBeforeAnyFolderIsMade(folder: String) async throws {
        await #expect(throws: WorktreeError.unknownFolder(folder)) {
            try await git.add(at: path, start: .newBranch("x", base: "feature"), checkout: .sparse(["src", folder]), in: repo)
        }

        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(throws: RepositorySetupFailure(status: 1)) { try fixture.run("rev-parse", "--verify", "--quiet", "refs/heads/x", in: repo) }
    }
}
