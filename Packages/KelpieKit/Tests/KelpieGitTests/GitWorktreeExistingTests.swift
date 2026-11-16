import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitWorktreeExistingTests {
    private let fixture: GitFixture
    private let git: GitWorktrees
    private let colleague: String
    private let repo: String
    private let path: String

    /// `repo` and `colleague` are clones of a bare origin, and `colleague` pushes after `repo` cloned.
    init() throws {
        fixture = try GitFixture()
        let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }
        git = GitWorktrees { environment }
        let origin = "\(fixture.folder)/origin.git"
        colleague = "\(fixture.folder)/colleague"
        repo = "\(fixture.folder)/app"
        path = "\(fixture.folder)/workspaces/app/review"
        try FileManager.default.createDirectory(atPath: colleague, withIntermediateDirectories: true)
        try fixture.run("init", "-q", "--bare", "-b", "main", origin, in: fixture.folder)
        try fixture.run("init", "-q", "-b", "main", in: colleague)
        try fixture.commit("one", to: "a.txt", in: colleague)
        try fixture.run("remote", "add", "origin", origin, in: colleague)
        try fixture.run("push", "-q", "origin", "main", in: colleague)
        try fixture.run("clone", "-q", origin, repo, in: fixture.folder)
    }

    private func pushReview() throws {
        try fixture.run("switch", "-q", "-c", "review", in: colleague)
        try fixture.commit("r", to: "r.txt", in: colleague)
        try fixture.run("push", "-q", "origin", "review", in: colleague)
    }

    // Catches: a local branch recreated or reset, instead of opened as it is
    @Test func aLocalBranchOpensWithoutCreatingOne() async throws {
        try fixture.run("switch", "-q", "-c", "review", in: repo)
        try fixture.commit("local", to: "l.txt", in: repo)
        try fixture.run("switch", "-q", "main", in: repo)
        let branches = try fixture.run("for-each-ref", "--format=%(refname) %(objectname)", "refs/heads", in: repo)

        let added = try await git.add(at: path, start: .existing("review"), in: repo)

        #expect(try fixture.run("branch", "--show-current", in: path) == "review")
        #expect(try fixture.run("rev-parse", "HEAD", in: path) == fixture.run("rev-parse", "review", in: repo))
        #expect(try fixture.run("for-each-ref", "--format=%(refname) %(objectname)", "refs/heads", in: repo) == branches)
        #expect(added.note == nil)
    }

    // Catches: an origin branch opened detached, without an upstream, or as it was at the last fetch
    @Test func anOriginOnlyBranchGetsALocalBranchThatTracksIt() async throws {
        try pushReview()

        let added = try await git.add(at: path, start: .existing("origin/review"), in: repo)

        #expect(try fixture.run("branch", "--show-current", in: path) == "review")
        #expect(try fixture.run("rev-parse", "HEAD", in: path) == fixture.run("rev-parse", "review", in: colleague))
        #expect(try fixture.run("rev-parse", "--abbrev-ref", "review@{upstream}", in: repo) == "origin/review")
        #expect(added.note == nil)
    }

    // Catches: an offline fetch failing the open instead of using the last fetched commit
    @Test func anOriginBranchThatCannotBeFetchedOpensAtTheLastFetchedCommitWithANote() async throws {
        try pushReview()
        try fixture.run("fetch", "-q", "origin", in: repo)
        let fetched = try fixture.run("rev-parse", "origin/review", in: repo)
        try fixture.run("remote", "set-url", "origin", "\(fixture.folder)/gone.git", in: repo)

        let added = try await git.add(at: path, start: .existing("origin/review"), in: repo)

        #expect(try fixture.run("rev-parse", "HEAD", in: path) == fetched)
        #expect(added == WorktreeAddition(unfetched: "origin/review"))
    }

    // Catches: an origin branch whose local branch exists failing, or a second local branch made for it
    @Test func anOriginBranchWithALocalBranchOpensTheLocalBranch() async throws {
        try pushReview()
        try fixture.run("fetch", "-q", "origin", in: repo)
        try fixture.run("branch", "review", "main", in: repo)

        let added = try await git.add(at: path, start: .existing("origin/review"), in: repo)

        #expect(try fixture.run("branch", "--show-current", in: path) == "review")
        #expect(try fixture.run("rev-parse", "HEAD", in: path) == fixture.run("rev-parse", "main", in: repo))
        #expect(added.note == "the local branch review was opened, which is 1 commit behind origin/review")
    }

    // Catches: the user expecting origin's commits silently given a local branch that holds others
    @Test(arguments: [
        (0, false, nil),
        (2, false, "the local branch review was opened, which is 2 commits ahead of origin/review"),
        (1, true, "the local branch review was opened, which is 1 commit ahead of and 1 commit behind origin/review"),
    ])
    func anOriginBranchWithALocalBranchSaysHowTheLocalBranchDiffers(local: Int, isBehind: Bool, note: String?) async throws {
        try pushReview()
        try fixture.run("fetch", "-q", "origin", in: repo)
        try fixture.run("branch", "review", isBehind ? "main" : "origin/review", in: repo)
        try fixture.run("switch", "-q", "review", in: repo)
        for index in 0 ..< local {
            try fixture.commit("local \(index)", to: "l\(index).txt", in: repo)
        }
        try fixture.run("switch", "-q", "main", in: repo)

        let added = try await git.add(at: path, start: .existing("origin/review"), in: repo)

        #expect(added.note == note)
    }

    // Catches: git's own refusal reaching the user without the worktree that holds the branch
    @Test(arguments: ["main", "origin/main"])
    func aBranchCheckedOutElsewhereIsRefusedWithThatWorktree(existing: String) async throws {
        let error = WorktreeError.checkedOut(branch: "main", worktree: repo)

        await #expect(throws: error) { try await git.add(at: path, start: .existing(existing), in: repo) }
        #expect(error.description == "the branch main is checked out in \(repo)")
        #expect(!FileManager.default.fileExists(atPath: path))
    }

    @Test(arguments: ["nope", "origin/nope", "origin/a:b", "-x", "origin/-x"])
    func anUnknownBranchMakesNoFolderOrBranch(existing: String) async throws {
        await #expect(throws: WorktreeError.unknownBranch(existing)) {
            try await git.add(at: path, start: .existing(existing), in: repo)
        }
        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(try fixture.run("branch", "--list", "nope", in: repo).isEmpty)
    }
}
