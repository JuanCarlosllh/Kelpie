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

    @Test func aNewWorktreeIsANewBranchAtTheCommitOfMainWithNoUpstream() async throws {
        let repo = try repository()
        let path = "\(folder)/workspaces/app/acme-1-try-it"

        try await git.add(at: path, start: .newBranch("ACME-1/Try-It"), in: repo)

        #expect(try run("rev-parse", "HEAD", in: path) == run("rev-parse", "main", in: repo))
        #expect(try run("symbolic-ref", "HEAD", in: path) == "refs/heads/ACME-1/Try-It")
        #expect(throws: GitSetupFailure(status: 1)) { try run("config", "--get", "branch.ACME-1/Try-It.merge", in: repo) }
        let list = try await git.list(in: repo)
        #expect(list.map(\.path) == [repo, path])
        #expect(list.last?.branch == "ACME-1/Try-It")
    }

    @Test(arguments: ["-x", "HEAD", "a..b", "feat.lock", "two words"])
    func aNameGitCannotUseAsABranchMakesNoWorktree(branch: String) async throws {
        let repo = try repository()
        let path = "\(folder)/workspaces/app/x"

        await #expect(throws: WorktreeError.invalidBranch) { try await git.add(at: path, start: .newBranch(branch), in: repo) }
        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(try branches(in: repo) == ["main"])
    }

    @Test func anExistingBranchIsNeverReusedForANewWorktree() async throws {
        let repo = try repository()
        let path = "\(folder)/workspaces/app/x"
        try run("branch", "taken", in: repo)

        await #expect(throws: WorktreeError.branchExists) { try await git.add(at: path, start: .newBranch("taken"), in: repo) }
        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(try await git.list(in: repo).count == 1)
    }

    @Test func aRepositoryWithoutMainUsesTheOlderDefaultBranch() async throws {
        let repo = try repository(branch: "master")

        try await git.add(at: "\(folder)/workspaces/app/x", start: .newBranch("x"), in: repo)

        #expect(try await git.list(in: repo).count == 2)
    }

    @Test func aRepositoryWithoutEitherDefaultBranchGetsNoWorktree() async throws {
        let repo = try repository(branch: "trunk")
        let path = "\(folder)/workspaces/app/x"

        await #expect(throws: WorktreeError.noMainBranch) { try await git.add(at: path, start: .newBranch("x"), in: repo) }
        #expect(!FileManager.default.fileExists(atPath: path))
    }

    @Test func aFolderOutsideGitIsNotARepository() async throws {
        let plain = "\(folder)/plain"
        try FileManager.default.createDirectory(atPath: plain, withIntermediateDirectories: true)

        await #expect(throws: WorktreeError.notRepository) { try await git.list(in: plain) }
        await #expect(throws: WorktreeError.notRepository) { try await git.list(in: "\(folder)/missing") }
        await #expect(throws: WorktreeError.notRepository) { try await git.add(at: "\(folder)/workspaces/plain/x", start: .newBranch("x"), in: plain) }
    }

    @Test func anExistingFolderIsNeverReusedAsAWorktree() async throws {
        let repo = try repository()
        let path = "\(folder)/workspaces/app/taken"
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)

        await #expect(throws: WorktreeError.folderExists) { try await git.add(at: path, start: .newBranch("taken"), in: repo) }
        #expect(try await git.list(in: repo).count == 1)
    }

    @Test func aGitDirectoryFromTheShellDoesNotRedirectGit() async throws {
        let repo = try repository()

        let list = try await Self.adapter(adding: ["GIT_DIR": "/nonexistent", "GIT_WORK_TREE": "/nonexistent"]).list(in: repo)

        #expect(list.map(\.path) == [repo])
    }

    @Test func aHungGitIsStoppedSoARefreshCannotHangForever() async throws {
        let result = try await ToolProcess.run(["-c", "alias.nap=!exec sleep 1", "nap"], tool: "git", environment: Self.isolated, timeout: .milliseconds(100))

        #expect(result.timedOut)
    }

    private func worktree(_ name: String, in repo: String) async throws -> String {
        let path = "\(folder)/workspaces/app/\(name)"
        try run("worktree", "add", "-q", "--detach", path, "main", in: repo)
        return path
    }

    private func commit(_ file: String, _ text: String? = nil, on branch: String, in path: String) throws {
        try run("switch", "-q", "-c", branch, in: path)
        try commit(file, text, in: path)
    }

    private func commit(_ file: String, _ text: String? = nil, in path: String) throws {
        try Data((text ?? file).utf8).write(to: URL(fileURLWithPath: "\(path)/\(file)"))
        try run("add", file, in: path)
        try run("commit", "-q", "-m", file, in: path)
    }

    private func branches(in repo: String) throws -> [String] {
        try run("branch", "--format=%(refname:short)", in: repo).split(separator: "\n").map(String.init)
    }

    @Test func aWorktreeTakesTheBranchesItCheckedOutButNotMainOrAnotherWorktreesBranch() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)
        for branch in ["feat-a", "taken", "feat-b"] {
            try run("switch", "-q", "-c", branch, in: path)
        }
        try run("switch", "-q", "--detach", "main", in: path)
        try run("switch", "-q", "feat-b", in: path)
        try run("branch", "made-in-base", in: repo)
        try run("worktree", "add", "-q", "\(folder)/workspaces/app/y", "taken", in: repo)

        let deletion = try await git.deletion(of: path, in: repo)

        #expect(deletion == WorktreeDeletion(
            path: path,
            isListed: true,
            mainBranch: "main",
            branches: [DeletedBranch(name: "feat-a", isMerged: true), DeletedBranch(name: "feat-b", isMerged: true)],
            isDirty: false,
        ))
    }

    @Test func aBranchIsMergedWhenMainOrOriginMainAlreadyHasItsChanges() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)
        try commit("squashed.txt", on: "squashed", in: path)
        try run("merge", "-q", "--squash", "squashed", in: repo)
        try run("commit", "-q", "-m", "squash", in: repo)
        try commit("open.txt", on: "open", in: path)
        try run("switch", "-q", "--detach", "main", in: path)
        try commit("pushed.txt", on: "pushed", in: path)
        try run("update-ref", "refs/remotes/origin/main", "pushed", in: repo)

        let deletion = try await git.deletion(of: path, in: repo)

        #expect(deletion.branches == [
            DeletedBranch(name: "open", isMerged: false),
            DeletedBranch(name: "pushed", isMerged: true),
            DeletedBranch(name: "squashed", isMerged: true),
        ])
    }

    @Test func untrackedFilesMakeAWorktreeDirtyButIgnoredOnesDoNot() async throws {
        let repo = try repository()
        try Data("build/\n".utf8).write(to: URL(fileURLWithPath: "\(repo)/.gitignore"))
        try run("add", ".gitignore", in: repo)
        try run("commit", "-q", "-m", "ignore", in: repo)
        let path = try await worktree("x", in: repo)
        try FileManager.default.createDirectory(atPath: "\(path)/build", withIntermediateDirectories: true)
        try Data("out".utf8).write(to: URL(fileURLWithPath: "\(path)/build/out"))

        #expect(try await !git.deletion(of: path, in: repo).isDirty)

        try Data("note".utf8).write(to: URL(fileURLWithPath: "\(path)/note.txt"))
        #expect(try await git.deletion(of: path, in: repo).isDirty)
    }

    @Test func aWorktreeWhoseFolderIsGoneTakesOnlyItsCurrentBranch() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)
        try run("switch", "-q", "-c", "feat-a", in: path)
        try run("switch", "-q", "-c", "feat-b", in: path)
        try FileManager.default.removeItem(atPath: path)

        let deletion = try await git.deletion(of: path, in: repo)

        #expect(deletion == WorktreeDeletion(
            path: path,
            isListed: true,
            mainBranch: "main",
            branches: [DeletedBranch(name: "feat-b", isMerged: true)],
            isDirty: false,
        ))
    }

    @Test func aWorktreeGitDoesNotListTakesNothing() async throws {
        let repo = try repository()
        let path = "\(folder)/workspaces/app/never"

        #expect(try await git.deletion(of: path, in: repo) == WorktreeDeletion(path: path, isListed: false, mainBranch: "main", branches: [], isDirty: false))
    }

    @Test func aLockedWorktreeIsCheckedAndReportedLocked() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)
        try run("worktree", "lock", "--reason", "initializing", path, in: repo)

        #expect(try await git.deletion(of: path, in: repo).isLocked)
    }

    @Test func aDetachedCommitThatNoBranchHoldsIsLostWork() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)

        try commit("lone.txt", in: path)

        #expect(try await git.deletion(of: path, in: repo).hasDetachedWork)
    }

    @Test func aDetachedHeadThatMainOrABranchOfTheBaseHoldsLosesNothing() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)
        #expect(try await !git.deletion(of: path, in: repo).hasDetachedWork)

        try commit("kept.txt", in: path)
        try run("branch", "made-in-base", run("rev-parse", "HEAD", in: path), in: repo)

        #expect(try await !git.deletion(of: path, in: repo).hasDetachedWork)
    }

    @Test func aDetachedHeadThatOnlyADeletedBranchHoldsIsLostWork() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)
        try commit("feature.txt", on: "feat-a", in: path)
        try run("switch", "-q", "--detach", in: path)

        let deletion = try await git.deletion(of: path, in: repo)

        #expect(deletion.branches == [DeletedBranch(name: "feat-a", isMerged: false)])
        #expect(deletion.hasDetachedWork)
    }

    @Test func deletingRemovesTheFolderWithItsChangesAndOnlyTheNamedBranches() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)
        try run("switch", "-q", "-c", "feat-a", in: path)
        try commit("open.txt", on: "feat-b", in: path)
        try Data("note".utf8).write(to: URL(fileURLWithPath: "\(path)/note.txt"))

        try await git.delete(at: path, in: repo, branches: ["feat-b"], unlocking: false)

        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(try await git.list(in: repo).map(\.path) == [repo])
        #expect(try branches(in: repo) == ["feat-a", "main"])
    }

    @Test func aBranchGitKeepsIsReportedAfterTheFolderIsGone() async throws {
        let repo = try repository()
        let path = try await worktree("x", in: repo)
        try run("worktree", "add", "-q", "-b", "held", "\(folder)/workspaces/app/y", "main", in: repo)

        await #expect(throws: WorktreeError.branchesKept) { try await git.delete(at: path, in: repo, branches: ["held"], unlocking: false) }

        #expect(!FileManager.default.fileExists(atPath: path))
        #expect(try branches(in: repo) == ["held", "main"])
    }

    @Test func worktreesLiveUnderTheHomeFolderUnlessTheEnvironmentMovesThem() {
        #expect(GitWorktrees.root(environment: [:], home: "/Users/me") == "/Users/me/kelpie/workspaces")
        #expect(GitWorktrees.root(environment: ["KELPIE_WORKSPACES": ""], home: "/Users/me") == "/Users/me/kelpie/workspaces")
        #expect(GitWorktrees.root(environment: ["KELPIE_WORKSPACES": "/tmp/w"], home: "/Users/me") == "/tmp/w")
    }
}

extension GitWorktreesTests {
    /// Points origin/main at main plus the squash of the branch, if any, then one commit for each later guide.
    private func origin(squashing branch: String?, then guides: [String], in path: String) throws {
        let current = try run("branch", "--show-current", in: path)
        try run("switch", "-q", "--detach", "main", in: path)
        if let branch {
            try run("merge", "-q", "--squash", branch, in: path)
            try run("commit", "-q", "-m", "squash \(branch)", in: path)
        }
        for guide in guides {
            try commit("guide.md", guide, in: path)
        }
        try run("update-ref", "refs/remotes/origin/main", "HEAD", in: path)
        try run("switch", "-q", current, in: path)
    }

    private func guideWorktree(adding line: String, on branch: String) async throws -> (repo: String, path: String) {
        let repo = try repository()
        try commit("guide.md", "Inventory\nSoftware\nUsers\n", in: repo)
        let path = try await worktree("x", in: repo)
        try commit("guide.md", "\(line)\nInventory\nSoftware\nUsers\n", on: branch, in: path)
        return (repo, path)
    }

    @Test func aSquashMergeStaysMergedWhenLaterCommitsOnOriginMainEditItsLines() async throws {
        let (repo, path) = try await guideWorktree(adding: "AI", on: "datasets")
        try origin(squashing: "datasets", then: ["AI governance\nInventory\nSoftware\nUsers\n"], in: path)

        #expect(try await git.deletion(of: path, in: repo).branches == [DeletedBranch(name: "datasets", isMerged: true)])
    }

    @Test func workCommittedAfterItsSquashMergeKeepsABranchUnmerged() async throws {
        let (repo, path) = try await guideWorktree(adding: "AI", on: "datasets")
        try origin(squashing: "datasets", then: ["AI governance\nInventory\nSoftware\nUsers\n"], in: path)
        try commit("notes.md", in: path)

        #expect(try await git.deletion(of: path, in: repo).branches == [DeletedBranch(name: "datasets", isMerged: false)])
    }

    @Test func aBranchThatNeverLandedStaysUnmergedWhileOriginMainEditsItsFiles() async throws {
        let (repo, path) = try await guideWorktree(adding: "AI", on: "datasets")
        try origin(squashing: nil, then: ["Inventory\nSoftware\nUsers\nWarranty\n", "Assets\nInventory\nSoftware\nUsers\nWarranty\n"], in: path)

        #expect(try await git.deletion(of: path, in: repo).branches == [DeletedBranch(name: "datasets", isMerged: false)])
    }

    /// The bound keeps a stale branch from stalling the confirmation, at the cost of a squash that lands after many edits of its files.
    @Test(arguments: zip([9, 10], [true, false]))
    func onlyTheFirstTenCommitsThatTouchItsFilesSinceItsLastCommitCanHoldItsSquash(earlierEdits: Int, isFound: Bool) async throws {
        let rows = (1 ... earlierEdits).map { count in "Inventory\nSoftware\nUsers\n" + (1 ... count).map { "Row \($0)\n" }.joined() }
        let (repo, path) = try await guideWorktree(adding: "AI", on: "datasets")
        try origin(squashing: nil, then: rows, in: path)
        try run("update-ref", "refs/heads/main", "refs/remotes/origin/main", in: repo)
        try origin(squashing: "datasets", then: ["AI governance\n" + rows[earlierEdits - 1]], in: path)

        #expect(try await git.deletion(of: path, in: repo).branches == [DeletedBranch(name: "datasets", isMerged: isFound)])
    }

    // Catches: the conflict found only by git, after the parent folder was made, with a message that names nothing
    @Test func aBranchUnderAnExistingBranchFailsBeforeAnyFolderIsMade() async throws {
        let repo = try repository()
        try run("branch", "ACME-12", in: repo)

        let conflict = WorktreeError.branchConflict(existing: "ACME-12", new: "ACME-12/fix")
        await #expect(throws: conflict) { try await git.add(at: "\(folder)/workspaces/app/acme-12-fix", start: .newBranch("ACME-12/fix"), in: repo) }
        #expect(!FileManager.default.fileExists(atPath: "\(folder)/workspaces"))
    }

    // Catches: acme-12 and ACME-12/fix passing the check on a case-insensitive volume, so git fails and names no branch
    @Test func aBranchUnderAnExistingBranchOfAnotherCaseNamesTheConflict() async throws {
        let repo = try repository()
        try run("branch", "acme-12", in: repo)
        let conflict = WorktreeError.branchConflict(existing: "acme-12", new: "ACME-12/fix")
        await #expect(throws: conflict) { try await git.add(at: "\(folder)/workspaces/app/acme-12-fix", start: .newBranch("ACME-12/fix"), in: repo) }
    }
}

private struct GitSetupFailure: Error, Equatable {
    let status: Int32
}
