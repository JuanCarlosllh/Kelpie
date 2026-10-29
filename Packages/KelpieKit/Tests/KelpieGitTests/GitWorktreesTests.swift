import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitWorktreesTests {
    private static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    private let folder: String
    private let git: GitWorktrees

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
        git = Self.adapter()
    }

    private static func adapter(adding extra: [String: String] = [:]) -> GitWorktrees {
        let environment = ProcessInfo.processInfo.environment.merging(isolated) { _, new in new }.merging(extra) { _, new in new }
        return GitWorktrees { environment }
    }

    @discardableResult
    private func run(_ arguments: String..., in directory: String) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", directory] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw GitSetupFailure(status: process.terminationStatus) }
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func repository(branch: String = "main") throws -> String {
        let repo = "\(folder)/app"
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try run("init", "-q", "-b", branch, in: repo)
        try run("commit", "-q", "--allow-empty", "-m", "first", in: repo)
        return repo
    }

    @Test func aNewRepositoryListsItsMainWorktree() async throws {
        let repo = try repository()

        let list = try await git.list(in: repo)

        #expect(try list == [Worktree(path: repo, head: run("rev-parse", "HEAD", in: repo), branch: "main", isPrunable: false)])
    }

    @Test func aNewWorktreeChecksOutTheCommitOfMainWithoutABranch() async throws {
        let repo = try repository()
        let path = "\(folder)/workspaces/app/acme-1-try-it"

        try await git.add(at: path, in: repo)

        #expect(try run("rev-parse", "HEAD", in: path) == run("rev-parse", "main", in: repo))
        #expect(throws: GitSetupFailure(status: 1)) { try run("symbolic-ref", "-q", "HEAD", in: path) }
        let list = try await git.list(in: repo)
        #expect(list.map(\.path) == [repo, path])
        #expect(list.last?.branch == nil)
    }

    @Test func aRepositoryWithoutMainUsesTheOlderDefaultBranch() async throws {
        let repo = try repository(branch: "master")

        try await git.add(at: "\(folder)/workspaces/app/x", in: repo)

        #expect(try await git.list(in: repo).count == 2)
    }

    @Test func aRepositoryWithoutEitherDefaultBranchGetsNoWorktree() async throws {
        let repo = try repository(branch: "trunk")
        let path = "\(folder)/workspaces/app/x"

        await #expect(throws: WorktreeError.noMainBranch) { try await git.add(at: path, in: repo) }
        #expect(!FileManager.default.fileExists(atPath: path))
    }

    @Test func aFolderOutsideGitIsNotARepository() async throws {
        let plain = "\(folder)/plain"
        try FileManager.default.createDirectory(atPath: plain, withIntermediateDirectories: true)

        await #expect(throws: WorktreeError.notRepository) { try await git.list(in: plain) }
        await #expect(throws: WorktreeError.notRepository) { try await git.list(in: "\(folder)/missing") }
        await #expect(throws: WorktreeError.notRepository) { try await git.add(at: "\(folder)/workspaces/plain/x", in: plain) }
    }

    @Test func anExistingFolderIsNeverReusedAsAWorktree() async throws {
        let repo = try repository()
        let path = "\(folder)/workspaces/app/taken"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)

        await #expect(throws: WorktreeError.folderExists) { try await git.add(at: path, in: repo) }
        #expect(try await git.list(in: repo).count == 1)
    }

    @Test func aGitDirectoryFromTheShellDoesNotRedirectGit() async throws {
        let repo = try repository()

        let list = try await Self.adapter(adding: ["GIT_DIR": "/nonexistent", "GIT_WORK_TREE": "/nonexistent"]).list(in: repo)

        #expect(list.map(\.path) == [repo])
    }

    @Test func aHungGitIsStoppedSoARefreshCannotHangForever() async throws {
        let result = try await GitProcess.run(["-c", "alias.nap=!exec sleep 1", "nap"], environment: Self.isolated, timeout: .milliseconds(100))

        #expect(result.timedOut)
    }

    @Test func worktreesLiveUnderTheHomeFolderUnlessTheEnvironmentMovesThem() {
        #expect(GitWorktrees.root(environment: [:], home: "/Users/me") == "/Users/me/kelpie/workspaces")
        #expect(GitWorktrees.root(environment: ["KELPIE_WORKSPACES": ""], home: "/Users/me") == "/Users/me/kelpie/workspaces")
        #expect(GitWorktrees.root(environment: ["KELPIE_WORKSPACES": "/tmp/w"], home: "/Users/me") == "/tmp/w")
    }
}

private struct GitSetupFailure: Error, Equatable {
    let status: Int32
}
