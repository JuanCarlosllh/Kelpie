import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitChangesTests {
    private let fixture: GitFixture
    private let git: GitChanges

    init() throws {
        fixture = try GitFixture()
        git = fixture.changes
    }

    @Test func aBranchListsItsUncommittedFilesItsCommitsAndEverythingItChanged() async throws {
        let repo = try fixture.repository()
        try fixture.commit("b1\nb2\n", to: "b.txt", in: repo)
        try fixture.write("one\nTWO\n", to: "a.txt", in: repo)
        try fixture.write("c\n", to: "c.txt", in: repo)
        try fixture.run("add", "c.txt", in: repo)
        try fixture.write("d1\nd2\nd3", to: "notes/d.txt", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.branch == "feature")
        #expect(changes.base?.name == "main")
        let head = try fixture.run("rev-parse", "HEAD", in: repo)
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
        let repo = try fixture.repository()
        try fixture.commit("b\n", to: "b.txt", in: repo)
        try fixture.run("switch", "-q", "main", in: repo)
        try fixture.commit("m\n", to: "m.txt", in: repo)
        try fixture.run("switch", "-q", "feature", in: repo)
        try fixture.run("merge", "-q", "-m", "merge main", "main", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.commits.map(\.subject) == ["merge main", "write b.txt"])
        #expect(changes.commits.first?.isMerge == true)
        #expect(changes.commits.first?.files.isEmpty == true)
        #expect(changes.branchFiles.map(\.path) == ["b.txt"])
    }

    @Test func aRemoteMainAheadOfTheLocalOneIsTheBase() async throws {
        let repo = try fixture.repository()
        try fixture.run("switch", "-q", "main", in: repo)
        try fixture.commit("m\n", to: "m.txt", in: repo)
        try fixture.run("update-ref", "refs/remotes/origin/main", "HEAD", in: repo)
        try fixture.run("reset", "-q", "--hard", "HEAD~1", in: repo)
        try fixture.run("switch", "-q", "feature", in: repo)
        try fixture.run("merge", "-q", "-m", "merge origin", "origin/main", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.base?.name == "origin/main")
        #expect(changes.branchFiles.isEmpty)
    }

    @Test func aDetachedHeadKeepsItsCommits() async throws {
        let repo = try fixture.repository()
        try fixture.commit("b\n", to: "b.txt", in: repo)
        try fixture.run("switch", "-q", "--detach", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.branch == nil)
        #expect(changes.commits.map(\.subject) == ["write b.txt"])
    }

    @Test func aBranchWithoutCommitsOfItsOwnListsOnlyWhatIsUncommitted() async throws {
        let repo = try fixture.repository()
        try fixture.write("one\n", to: "a.txt", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.commits.isEmpty)
        #expect(changes.branchFiles == changes.uncommitted)
    }

    @Test func withoutAMainBranchOnlyUncommittedChangesAreListed() async throws {
        let repo = try fixture.repository(main: "trunk")
        try fixture.commit("b\n", to: "b.txt", in: repo)
        try fixture.write("x\n", to: "x.txt", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.base == nil)
        #expect(changes.commits.isEmpty)
        #expect(changes.uncommitted.map(\.path) == ["x.txt"])
        #expect(changes.branchFiles == changes.uncommitted)
    }

    @Test func aRepositoryWithoutCommitsAndAPlainFolderAreNamed() async throws {
        let empty = "\(fixture.folder)/empty"
        try FileManager.default.createDirectory(atPath: empty, withIntermediateDirectories: true)
        try fixture.run("init", "-q", "-b", "main", in: empty)
        await #expect(throws: ChangeError.noCommits) { try await git.changes(in: empty) }

        let plain = "\(fixture.folder)/plain"
        try FileManager.default.createDirectory(atPath: plain, withIntermediateDirectories: true)
        await #expect(throws: ChangeError.notRepository) { try await git.changes(in: plain) }
    }

    /// An untracked link may point anywhere on the disk, so its target is never read.
    @Test func anUntrackedSymlinkIsListedWithoutReadingItsTarget() async throws {
        let repo = try fixture.repository()
        try fixture.write("secret\n", to: "outside.txt", in: fixture.folder)
        try FileManager.default.createSymbolicLink(atPath: "\(repo)/link", withDestinationPath: "\(fixture.folder)/outside.txt")

        let changes = try await git.changes(in: repo)

        #expect(changes.uncommitted == [FileChange(path: "link", previousPath: nil, status: .untracked, additions: nil, deletions: nil)])
    }

    @Test func anUntrackedBinaryFileHasNoLineCounts() async throws {
        let repo = try fixture.repository()
        try Data([0x00, 0x01, 0x0A]).write(to: URL(fileURLWithPath: "\(repo)/blob.bin"))

        let changes = try await git.changes(in: repo)

        #expect(changes.uncommitted.first?.additions == nil)
    }

    /// A plain `git status` refreshes the index after a touch, which would retrigger the watcher and race the agent's own `git add`.
    @Test func aRefreshNeverWritesTheIndexOrTakesItsLock() async throws {
        let repo = try fixture.repository()
        let index = "\(repo)/.git/index"
        let past = Date(timeIntervalSince1970: 1_790_000_000)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: index)
        try fixture.write("one\ntwo\n", to: "a.txt", in: repo)

        _ = try await git.changes(in: repo)

        let modified = try FileManager.default.attributesOfItem(atPath: index)[.modificationDate] as? Date
        #expect(modified == past)
        #expect(!FileManager.default.fileExists(atPath: "\(index).lock"))
    }

    /// A linked worktree keeps HEAD and its index in its own git folder, which is where a commit shows first.
    @Test func aLinkedWorktreeNamesItsOwnGitFolder() async throws {
        let repo = try fixture.repository()
        let linked = "\(fixture.folder)/linked"
        try fixture.run("worktree", "add", "-q", "-b", "other", linked, in: repo)

        let folders = try await git.folders(of: linked)

        #expect(folders.root == linked)
        #expect(folders.gitDir == "\(repo)/.git/worktrees/linked")
    }

    @Test func onlyIgnoredPathsAreNamedIgnored() async throws {
        let repo = try fixture.repository()
        try fixture.commit("build/\n", to: ".gitignore", in: repo)

        let ignored = await git.ignored(["\(repo)/build/out.o", "\(repo)/a.txt", "\(repo)/new.txt"], in: repo)

        #expect(ignored == ["\(repo)/build/out.o"])
    }

    /// git checks by content an entry as new as the index file, and a newer copy hid a same-size edit made in the second of the last commit.
    @Test func theIndexCopyKeepsTheDateOfTheIndex() throws {
        let index = "\(fixture.folder)/index"
        let past = Date(timeIntervalSince1970: 1_790_000_000)
        try fixture.write("index bytes", to: "index", in: fixture.folder)
        try FileManager.default.setAttributes([.modificationDate: past], ofItemAtPath: index)

        let copy = try #require(GitChanges.copy(index: index))
        defer { try? FileManager.default.removeItem(atPath: copy) }

        #expect(FileManager.default.contents(atPath: copy) == Data("index bytes".utf8))
        #expect(try FileManager.default.attributesOfItem(atPath: copy)[.modificationDate] as? Date == past)
    }

    /// A merge in progress lists main's files as uncommitted, so the section must say why.
    @Test func aMergeInProgressIsNamed() async throws {
        let repo = try fixture.repository()
        try fixture.commit("feature\n", to: "a.txt", in: repo)
        try fixture.run("switch", "-q", "main", in: repo)
        try fixture.commit("main\n", to: "a.txt", in: repo)
        try fixture.run("switch", "-q", "feature", in: repo)
        _ = try? fixture.run("merge", "-q", "main", in: repo)

        let changes = try await git.changes(in: repo)

        #expect(changes.operation == .merge)
        #expect(changes.uncommitted.first { $0.path == "a.txt" }?.status == .conflicted)
    }

    @Test func aQuietRepositoryHasNoOperation() async throws {
        let repo = try fixture.repository()
        #expect(try await git.changes(in: repo).operation == nil)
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
