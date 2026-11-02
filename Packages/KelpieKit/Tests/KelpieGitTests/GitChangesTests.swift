import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitChangesTests {
    private static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    private let folder: String
    private let git: GitChanges

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()),
            create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
        let environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        git = GitChanges { environment }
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

    private func write(_ text: String, to name: String, in repo: String) throws {
        let url = URL(fileURLWithPath: "\(repo)/\(name)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func commit(_ text: String, to name: String, in repo: String) throws {
        try write(text, to: name, in: repo)
        try run("add", name, in: repo)
        try run("commit", "-q", "-m", "write \(name)", in: repo)
    }

    /// main holds `a.txt`, and `feature` starts from it.
    private func repository(main: String = "main") throws -> String {
        let repo = "\(folder)/app"
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try run("init", "-q", "-b", main, in: repo)
        try commit("one\ntwo\n", to: "a.txt", in: repo)
        try run("switch", "-q", "-c", "feature", in: repo)
        return repo
    }

    @Test func aBranchListsItsUncommittedFilesItsCommitsAndEverythingItChanged() async throws {
        let repo = try repository()
        try commit("b1\nb2\n", to: "b.txt", in: repo)
        try write("one\nTWO\n", to: "a.txt", in: repo)
        try write("c\n", to: "c.txt", in: repo)
        try run("add", "c.txt", in: repo)
        try write("d1\nd2\nd3", to: "notes/d.txt", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.branch == "feature")
        #expect(changes.base?.name == "main")
        let head = try run("rev-parse", "HEAD", in: repo)
        #expect(changes.head == head)
        #expect(changes.uncommitted == [
            FileChange(path: "a.txt", previousPath: nil, status: .modified, additions: 1, deletions: 1),
            FileChange(path: "c.txt", previousPath: nil, status: .added, additions: 1, deletions: 0),
            FileChange(path: "notes/d.txt", previousPath: nil, status: .untracked, additions: 3, deletions: 0),
        ])
        #expect(changes.commits.map(\.subject) == ["write b.txt"])
        #expect(changes.commits.first?.files.map(\.path) == ["b.txt"])
        #expect(changes.commitCount == 1)
        #expect(changes.branchFiles.map(\.path) == ["a.txt", "b.txt", "c.txt", "notes/d.txt"])
    }

    /// Merging main into the branch moves the merge base to main's tip, so main's own files stay out of the branch's work.
    @Test func mainMergedIntoTheBranchStaysOutOfItsWork() async throws {
        let repo = try repository()
        try commit("b\n", to: "b.txt", in: repo)
        try run("switch", "-q", "main", in: repo)
        try commit("m\n", to: "m.txt", in: repo)
        try run("switch", "-q", "feature", in: repo)
        try run("merge", "-q", "-m", "merge main", "main", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.commits.map(\.subject) == ["merge main", "write b.txt"])
        #expect(changes.commits.first?.isMerge == true)
        #expect(changes.commits.first?.files.isEmpty == true)
        #expect(changes.branchFiles.map(\.path) == ["b.txt"])
    }

    @Test func aRemoteMainAheadOfTheLocalOneIsTheBase() async throws {
        let repo = try repository()
        try run("switch", "-q", "main", in: repo)
        try commit("m\n", to: "m.txt", in: repo)
        try run("update-ref", "refs/remotes/origin/main", "HEAD", in: repo)
        try run("reset", "-q", "--hard", "HEAD~1", in: repo)
        try run("switch", "-q", "feature", in: repo)
        try run("merge", "-q", "-m", "merge origin", "origin/main", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.base?.name == "origin/main")
        #expect(changes.branchFiles.isEmpty)
    }

    @Test func aDetachedHeadKeepsItsCommits() async throws {
        let repo = try repository()
        try commit("b\n", to: "b.txt", in: repo)
        try run("switch", "-q", "--detach", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.branch == nil)
        #expect(changes.commits.map(\.subject) == ["write b.txt"])
    }

    @Test func aBranchWithoutCommitsOfItsOwnListsOnlyWhatIsUncommitted() async throws {
        let repo = try repository()
        try write("one\n", to: "a.txt", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.commits.isEmpty)
        #expect(changes.branchFiles == changes.uncommitted)
    }

    @Test func withoutAMainBranchOnlyUncommittedChangesAreListed() async throws {
        let repo = try repository(main: "trunk")
        try commit("b\n", to: "b.txt", in: repo)
        try write("x\n", to: "x.txt", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.base == nil)
        #expect(changes.commits.isEmpty)
        #expect(changes.uncommitted.map(\.path) == ["x.txt"])
        #expect(changes.branchFiles == changes.uncommitted)
    }

    @Test func aRepositoryWithoutCommitsAndAPlainFolderAreNamed() async throws {
        let empty = "\(folder)/empty"
        try FileManager.default.createDirectory(atPath: empty, withIntermediateDirectories: true)
        try run("init", "-q", "-b", "main", in: empty)
        await #expect(throws: ChangeError.noCommits) { try await git.changes(in: empty) }

        let plain = "\(folder)/plain"
        try FileManager.default.createDirectory(atPath: plain, withIntermediateDirectories: true)
        await #expect(throws: ChangeError.notRepository) { try await git.changes(in: plain) }
    }

    /// An untracked link may point anywhere on the disk, so its target is never read.
    @Test func anUntrackedSymlinkIsListedWithoutReadingItsTarget() async throws {
        let repo = try repository()
        try write("secret\n", to: "outside.txt", in: folder)
        try FileManager.default.createSymbolicLink(atPath: "\(repo)/link", withDestinationPath: "\(folder)/outside.txt")

        let changes = try await git.changes(in: repo)

        #expect(changes.uncommitted == [FileChange(path: "link", previousPath: nil, status: .untracked, additions: nil, deletions: nil)])
    }

    @Test func anUntrackedBinaryFileHasNoLineCounts() async throws {
        let repo = try repository()
        try Data([0x00, 0x01, 0x0A]).write(to: URL(fileURLWithPath: "\(repo)/blob.bin"))

        let changes = try await git.changes(in: repo)

        #expect(changes.uncommitted.first?.additions == nil)
    }

    /// A plain `git status` refreshes the index after a touch, which would retrigger the watcher and race the agent's own `git add`.
    @Test func aRefreshNeverWritesTheIndexOrTakesItsLock() async throws {
        let repo = try repository()
        let index = "\(repo)/.git/index"
        let past = Date(timeIntervalSince1970: 1_790_000_000)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: index)
        try write("one\ntwo\n", to: "a.txt", in: repo)

        _ = try await git.changes(in: repo)

        let modified = try FileManager.default.attributesOfItem(atPath: index)[.modificationDate] as? Date
        #expect(modified == past)
        #expect(!FileManager.default.fileExists(atPath: "\(index).lock"))
    }

    @Test func aHeadThatMovedDuringTheReadIsReadAgain() async throws {
        let reads = ReadLog(heads: ["first", "second"])
        let changes = try await GitChanges.settled { () async throws(ChangeError) in
            await reads.next()
        } head: { () async throws(ChangeError) in
            "second"
        }
        #expect(changes.head == "second")
        #expect(await reads.count == 2)
    }

    @Test func aHeadThatStayedIsReadOnce() async throws {
        let reads = ReadLog(heads: ["first", "second"])
        let changes = try await GitChanges.settled { () async throws(ChangeError) in
            await reads.next()
        } head: { () async throws(ChangeError) in
            "first"
        }
        #expect(changes.head == "first")
        #expect(await reads.count == 1)
    }
}

private actor ReadLog {
    private let heads: [String]
    private(set) var count = 0

    init(heads: [String]) {
        self.heads = heads
    }

    func next() -> SpaceChanges {
        defer { count += 1 }
        return SpaceChanges(head: heads[count], branch: nil, base: nil, uncommitted: [], commits: [], commitCount: 0, branchFiles: [])
    }
}

private struct GitSetupFailure: Error, Equatable {
    let status: Int32
}
