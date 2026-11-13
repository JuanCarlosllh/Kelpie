import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitWorktreeFetchTests {
    private let fixture: GitFixture
    private let git: GitWorktrees

    init() throws {
        fixture = try GitFixture()
        let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }
        git = GitWorktrees { environment }
    }

    @Test func fetchingMainMakesABranchMergedOnTheRemoteCountAsMerged() async throws {
        let remote = try fixture.repository()
        try fixture.run("switch", "-q", "main", in: remote)
        let repo = "\(fixture.folder)/clone"
        try fixture.run("clone", "-q", remote, repo, in: fixture.folder)
        let path = "\(fixture.folder)/workspaces/app/x"
        try fixture.run("worktree", "add", "-q", "-b", "done", path, "main", in: repo)
        try fixture.commit("b", to: "b.txt", in: path)
        try fixture.run("fetch", "-q", repo, "done", in: remote)
        try fixture.run("merge", "-q", "--squash", "FETCH_HEAD", in: remote)
        try fixture.run("commit", "-q", "-m", "squash", in: remote)

        #expect(try await git.deletion(of: path, in: repo).branches == [DeletedBranch(name: "done", isMerged: false)])
        #expect(await git.fetchMain(in: repo))
        #expect(try await git.deletion(of: path, in: repo).branches == [DeletedBranch(name: "done", isMerged: true)])
    }

    @Test func aRepositoryWithoutOriginFetchesNothing() async throws {
        let repo = try fixture.repository()

        #expect(await !git.fetchMain(in: repo))
    }
}
