import Foundation
import KelpieCore
import KelpieGit
import Testing

struct GitWorktreeRemovalTests {
    private static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    private let repo: String
    private let path: String
    private let git: GitWorktrees

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        let folder = try #require(Folder.realPath(temporary.path))
        let environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        git = GitWorktrees { environment }
        repo = "\(folder)/app"
        path = "\(folder)/workspaces/app/x"
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try Self.run("init", "-q", "-b", "main", in: repo)
        try Self.run("commit", "-q", "--allow-empty", "-m", "first", in: repo)
        try Self.run("worktree", "add", "-q", "--detach", path, "main", in: repo)
        try Data("build".utf8).write(to: URL(fileURLWithPath: "\(path)/output.bin"))
    }

    private static func run(_ arguments: String..., in directory: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", directory] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(isolated) { _, new in new }
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
    }

    private var siblings: [String] {
        get throws { try FileManager.default.contentsOfDirectory(atPath: (path as NSString).deletingLastPathComponent) }
    }

    // Catches: a deleted worktree's files left behind beside the other worktrees
    @Test func theFilesOfADeletedWorktreeAreErasedSoonAfter() async throws {
        try await git.delete(at: path, in: repo, branches: [], unlocking: false)

        #expect(!FileManager.default.fileExists(atPath: path))
        let deadline = ContinuousClock.now + .seconds(5)
        while try !siblings.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(try siblings.isEmpty)
    }

    // Catches: a failed remove that leaves the folder under its hidden name, where the user cannot find it
    @Test func aWorktreeGitRefusesToRemoveKeepsItsFolder() async throws {
        try Self.run("worktree", "lock", path, in: repo)

        await #expect(throws: WorktreeError.gitFailed) { try await git.delete(at: path, in: repo, branches: [], unlocking: false) }

        #expect(FileManager.default.fileExists(atPath: "\(path)/output.bin"))
        #expect(try siblings == ["x"])
        #expect(try await git.list(in: repo).first { $0.path == path }?.isLocked == true)
    }

    // Catches: a locked worktree that the confirmed deletion still leaves behind
    @Test func anUnlockingDeleteRemovesALockedWorktree() async throws {
        try Self.run("worktree", "lock", "--reason", "initializing", path, in: repo)

        try await git.delete(at: path, in: repo, branches: [], unlocking: true)

        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(try await git.list(in: repo).map(\.path) == [repo])
    }
}
