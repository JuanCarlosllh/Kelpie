import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitCheckoutHoldingTests {
    private let fixture: GitFixture
    private let git: GitWorktrees

    init() throws {
        fixture = try GitFixture()
        let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }
        git = GitWorktrees { environment }
    }

    @Test func aFileInsideACheckoutNamesItsTop() async throws {
        let repo = try fixture.repository()
        try FileManager.default.createDirectory(atPath: "\(repo)/deploy/env", withIntermediateDirectories: true)
        try fixture.write("x", to: "deploy/env/values.yaml", in: repo)

        #expect(await git.checkout(holding: "\(repo)/deploy/env/values.yaml") == repo)
    }

    // Catches: an agent's memory or temporary file outside git linked as a companion
    @Test func aFileOutsideGitAndAMissingFolderNameNone() async throws {
        let plain = "\(fixture.folder)/notes"
        try FileManager.default.createDirectory(atPath: plain, withIntermediateDirectories: true)

        #expect(await git.checkout(holding: "\(plain)/todo.md") == nil)
        #expect(await git.checkout(holding: "\(fixture.folder)/gone/todo.md") == nil)
    }
}
