import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitWorktreeBranchOverrideTests {
    private let fixture: GitFixture
    private let git: GitWorktrees

    init() throws {
        fixture = try GitFixture()
        let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }
        git = GitWorktrees { environment }
    }

    // Catches: an overridden branch that renames the folder, or a folder that renames the branch
    @Test func anOverriddenBranchKeepsTheFolderOfTheName() async throws {
        let repo = try fixture.repository()
        let path = "\(fixture.folder)/workspaces/app/fix-login"

        try await git.add(at: path, start: .newBranch("jc/feature/sign-in"), in: repo)

        #expect(try fixture.run("symbolic-ref", "HEAD", in: path) == "refs/heads/jc/feature/sign-in")
        #expect(try await git.list(in: repo).last == Worktree(
            path: path, head: fixture.run("rev-parse", "main", in: repo), branch: "jc/feature/sign-in", isPrunable: false,
        ))
    }

    @Test(arguments: [
        ("feature", WorktreeError.branchExists),
        ("feature/sign-in", .branchConflict(existing: "feature", new: "feature/sign-in")),
        ("sign in", .invalidBranch),
    ])
    func anOverriddenBranchGitWouldRefuseMakesNoFolder(branch: String, error: WorktreeError) async throws {
        let repo = try fixture.repository()

        await #expect(throws: error) { try await git.add(at: "\(fixture.folder)/workspaces/app/fix-login", start: .newBranch(branch), in: repo) }
        #expect(!FileManager.default.fileExists(atPath: "\(fixture.folder)/workspaces"))
    }
}
