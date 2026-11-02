import Foundation
import KelpieCore
import KelpieGit
import KelpieStore
@testable import KelpieUI
import Testing

@MainActor
private final class Reads {
    var count = 0
}

@MainActor
struct SourceControlTasksTests {
    private static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    private let repo: String
    private let space: Space
    private let tasks: SourceControlTasks
    private let reads = Reads()

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()),
            create: true,
        )
        repo = try #require(Folder.realPath(temporary.path)) + "/app"
        space = .worktree(repo)
        let environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        tasks = SourceControlTasks(reader: GitChanges { environment }, watcher: FolderEvents())
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try git("init", "-q", "-b", "main")
        try commit("build/\n", to: ".gitignore")
        try git("switch", "-q", "-c", "feature")
        tasks.onChange = { [reads] in reads.count += 1 }
    }

    private func git(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", repo] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    private func write(_ text: String, to name: String) throws {
        let url = URL(fileURLWithPath: "\(repo)/\(name)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func commit(_ text: String, to name: String) throws {
        try write(text, to: name)
        try git("add", name)
        try git("commit", "-q", "-m", "write \(name)")
    }

    private func eventually(within limit: Duration = .seconds(2), _ condition: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + limit
        while ContinuousClock.now < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }

    private func followed() async -> Bool {
        tasks.follow([space: repo])
        // The first read is not under test, and with the whole suite running it can wait seconds for the main actor.
        let read = await eventually(within: .seconds(20)) { tasks.refresh.changes[space] != nil }
        if !read { Issue.record("no first read, error: \(String(describing: tasks.refresh.errors[space]))") }
        return read
    }

    @Test func aWriteRefreshesAFollowedSpaceWithinTwoSeconds() async throws {
        #expect(await followed())
        try write("x\n", to: "new.txt")
        #expect(await eventually { tasks.refresh.changes[space]?.uncommitted.map(\.path) == ["new.txt"] })
    }

    /// A build writes thousands of ignored files, and none of them may cost a git read.
    @Test func aWriteUnderAnIgnoredFolderDoesNotRefresh() async throws {
        #expect(await followed())
        let before = reads.count
        try write("o\n", to: "build/out.o")
        try await Task.sleep(for: .milliseconds(1500))
        #expect(reads.count == before)
    }

    @Test func aCommitRefreshesTheLog() async throws {
        #expect(await followed())
        try commit("b\n", to: "b.txt")
        #expect(await eventually { tasks.refresh.changes[space]?.commits.map(\.subject) == ["write b.txt"] })
    }

    @Test func anUnfollowedSpaceIsNoLongerRead() async throws {
        #expect(await followed())
        tasks.follow([:])
        let before = reads.count
        try write("x\n", to: "new.txt")
        try await Task.sleep(for: .milliseconds(1500))
        #expect(reads.count == before)
    }

    /// An agent that stopped may have written files whose events the watcher merged away.
    @Test func anAgentThatStoppedRefreshesItsSpace() async {
        #expect(await followed())
        let before = reads.count
        tasks.refresh(space)
        #expect(await eventually { reads.count > before })
    }
}
