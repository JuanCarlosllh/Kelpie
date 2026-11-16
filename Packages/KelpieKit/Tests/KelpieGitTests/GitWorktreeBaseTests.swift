import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitWorktreeBaseTests {
    private let fixture: GitFixture
    private let git: GitWorktrees
    private let origin: String
    private let colleague: String
    private let repo: String
    private let path: String

    /// `origin` is bare, `repo` is a clone of it, and `colleague` is another clone that pushes after `repo` cloned.
    init() throws {
        fixture = try GitFixture()
        let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }
        git = GitWorktrees { environment }
        origin = "\(fixture.folder)/origin.git"
        colleague = "\(fixture.folder)/colleague"
        repo = "\(fixture.folder)/app"
        path = "\(fixture.folder)/workspaces/app/x"
        try FileManager.default.createDirectory(atPath: colleague, withIntermediateDirectories: true)
        try fixture.run("init", "-q", "--bare", "-b", "main", origin, in: fixture.folder)
        try fixture.run("init", "-q", "-b", "main", in: colleague)
        try fixture.commit("one", to: "a.txt", in: colleague)
        try fixture.run("remote", "add", "origin", origin, in: colleague)
        try fixture.run("push", "-q", "origin", "main", in: colleague)
        try fixture.run("clone", "-q", origin, repo, in: fixture.folder)
    }

    private func head(of folder: String, _ revision: String = "HEAD") throws -> String {
        try fixture.run("rev-parse", revision, in: folder)
    }

    @Test func aNewBranchStartsAtOriginsDefaultBranchAfterAFetch() async throws {
        try fixture.commit("two", to: "b.txt", in: colleague)
        try fixture.run("push", "-q", "origin", "main", in: colleague)

        let added = try await git.add(at: path, start: .newBranch("x"), in: repo)

        #expect(try head(of: path) == head(of: colleague))
        #expect(added.note == nil)
        #expect(throws: RepositorySetupFailure(status: 1)) { try fixture.run("config", "--get", "branch.x.merge", in: repo) }
    }

    // Catches: main assumed to be origin's default, when origin's HEAD names another branch
    @Test func originsHeadNamesTheDefaultBase() async throws {
        try fixture.run("push", "-q", "origin", "main:trunk", in: colleague)
        try fixture.run("symbolic-ref", "HEAD", "refs/heads/trunk", in: origin)
        try fixture.run("fetch", "-q", "origin", in: repo)
        try fixture.run("remote", "set-head", "origin", "--auto", in: repo)
        try fixture.run("commit", "-q", "--allow-empty", "-m", "trunk only", in: colleague)
        try fixture.run("push", "-q", "origin", "HEAD:trunk", in: colleague)

        #expect(try await git.defaultBase(in: repo) == "origin/trunk")
        try await git.add(at: path, start: .newBranch("x"), in: repo)
        #expect(try head(of: path) == head(of: colleague))
    }

    // Catches: a remote added by hand, which has no HEAD, falling back to the stale local branch
    @Test func withoutOriginsHeadMainOfOriginIsTheDefaultBase() async throws {
        try fixture.run("remote", "set-head", "origin", "--delete", in: repo)

        #expect(try await git.defaultBase(in: repo) == "origin/main")
    }

    @Test func aRepositoryWithoutOriginStartsFromTheLocalMain() async throws {
        try fixture.run("remote", "remove", "origin", in: colleague)
        try fixture.run("commit", "-q", "--allow-empty", "-m", "local only", in: colleague)

        let added = try await git.add(at: path, start: .newBranch("x"), in: colleague)

        #expect(try await git.defaultBase(in: colleague) == "main")
        #expect(try head(of: path) == head(of: colleague, "main"))
        #expect(added.note == nil)
    }

    @Test func aNewBranchCanStartAtALocalBranch() async throws {
        try fixture.run("switch", "-q", "-c", "feature", in: repo)
        try fixture.commit("f", to: "f.txt", in: repo)

        try await git.add(at: path, start: .newBranch("x", base: "feature"), in: repo)

        #expect(try head(of: path) == head(of: repo, "feature"))
    }

    // Catches: a branch of origin used as it was at the last fetch, or given an upstream because it starts on origin
    @Test func aBaseOnOriginIsFetchedFirstAndGivesNoUpstream() async throws {
        try fixture.run("switch", "-q", "-c", "release", in: colleague)
        try fixture.commit("r", to: "r.txt", in: colleague)
        try fixture.run("push", "-q", "origin", "release", in: colleague)

        let added = try await git.add(at: path, start: .newBranch("x", base: "origin/release"), in: repo)

        #expect(try head(of: path) == head(of: colleague, "release"))
        #expect(added.note == nil)
        #expect(throws: RepositorySetupFailure(status: 1)) { try fixture.run("config", "--get", "branch.x.merge", in: repo) }
    }

    // Catches: an offline fetch failing the creation instead of starting at the last fetched commit
    @Test func aFailedFetchStartsAtTheLastFetchedCommitWithANote() async throws {
        let fetched = try head(of: repo, "origin/main")
        try fixture.commit("two", to: "b.txt", in: colleague)
        try fixture.run("push", "-q", "origin", "main", in: colleague)
        try fixture.run("remote", "set-url", "origin", "\(fixture.folder)/gone.git", in: repo)

        let added = try await git.add(at: path, start: .newBranch("x"), in: repo)

        #expect(try head(of: path) == fetched)
        #expect(added == WorktreeAddition(unfetched: "origin/main"))
        #expect(added.note == "origin/main could not be fetched, so the worktree starts at its last fetched commit")
    }

    @Test(arguments: ["nope", "origin/nope", "origin/a:b", "origin/-x"])
    func anUnknownBaseMakesNoFolder(base: String) async throws {
        await #expect(throws: WorktreeError.unknownBase(base)) {
            try await git.add(at: path, start: .newBranch("x", base: base), in: repo)
        }
        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(try fixture.run("branch", "--list", "x", in: repo).isEmpty)
    }

    // Catches: suggestions that need a fetch, miss origin's branches, or list origin's HEAD as a branch
    @Test func branchesListLocalAndOriginBranchesWithoutFetching() async throws {
        try fixture.run("switch", "-q", "-c", "feature", in: repo)
        try fixture.run("worktree", "add", "-q", "-b", "busy", path, "main", in: repo)
        try fixture.run("push", "-q", "origin", "main:pushed-later", in: colleague)

        let listed = try await git.branches(in: repo)

        let committed = try Date(timeIntervalSince1970: #require(TimeInterval(fixture.run("log", "-1", "--format=%ct", "main", in: repo))))
        #expect(Set(listed.map(\.name)) == ["busy", "feature", "main", "origin/main"])
        #expect(listed.first { $0.name == "main" } == ListedBranch(
            name: "main", location: .local, committed: committed, upstream: "origin/main",
        ))
        #expect(listed.first { $0.name == "busy" }?.worktreePath == path)
        #expect(listed.first { $0.name == "feature" }?.worktreePath == repo)
        #expect(listed.first { $0.name == "origin/main" } == ListedBranch(name: "origin/main", location: .origin, committed: committed))
    }
}
