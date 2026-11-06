import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitWorktreeRebaseTests {
    private let fixture: GitFixture
    private let git: GitWorktrees

    init() throws {
        fixture = try GitFixture()
        let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }
        git = GitWorktrees { environment }
    }

    private func worktree(_ name: String, in repo: String, isRelative: Bool = false) throws -> String {
        let path = "\(fixture.folder)/workspaces/app/\(name)"
        try fixture.run("-c", "worktree.useRelativePaths=\(isRelative)", "worktree", "add", "-q", "--detach", path, "main", in: repo)
        return path
    }

    /// A failing exec stops the rebase after it replays the last commit, as an agent's conflict would.
    private func stopRebase(on branch: String?, in path: String) throws {
        if let branch { try fixture.run("switch", "-q", "-c", branch, in: path) }
        try fixture.commit("b", to: "b.txt", in: path)
        _ = try? fixture.run("rebase", "-x", "false", "HEAD~1", in: path)
    }

    // Catches: git's `detached` taken at its word, which folds an agent's rebasing worktree out of sight
    @Test(arguments: [false, true])
    func aWorktreeStoppedInARebaseKeepsItsBranch(inBase: Bool) async throws {
        let repo = try fixture.repository()
        let path = try inBase ? repo : worktree("x", in: repo)
        try stopRebase(on: "feat", in: path)

        let listed = try #require(try await git.list(in: repo).first { $0.path == path })

        #expect(listed.branch == nil && listed.rebasing == "feat" && !listed.isDetached)
    }

    // Catches: git's `detached HEAD` placeholder in head-name read as a branch
    @Test func aRebaseStartedOnADetachedHeadStaysDetached() async throws {
        let repo = try fixture.repository()
        let path = try worktree("x", in: repo)
        try stopRebase(on: nil, in: path)
        let headName = try fixture.run("rev-parse", "--path-format=absolute", "--git-path", "rebase-merge/head-name", in: path)
        #expect(try String(contentsOfFile: headName, encoding: .utf8) == "detached HEAD\n")

        let listed = try #require(try await git.list(in: repo).last)

        #expect(listed.rebasing == nil && listed.isDetached)
    }

    // Catches: the gitdir of a `.git` file resolved against the process folder instead of the worktree
    @Test func aWorktreeWithARelativeGitFileStillFindsItsRebase() async throws {
        let repo = try fixture.repository()
        let path = try worktree("x", in: repo, isRelative: true)
        #expect(try String(contentsOfFile: "\(path)/.git", encoding: .utf8).hasPrefix("gitdir: ../"))
        try stopRebase(on: "feat", in: path)

        #expect(try await git.list(in: repo).last?.rebasing == "feat")
    }
}

extension GitWorktreeRebaseTests {
    private func gitFolder(of path: String) throws -> String {
        try fixture.run("rev-parse", "--path-format=absolute", "--git-dir", in: path)
    }

    /// topic and the branch it rebases onto change a.txt differently, so the replay stops on a conflict.
    private func conflict(_ branch: String, in path: String, usesApply: Bool) throws {
        try fixture.run("switch", "-q", "-c", "upstream", in: path)
        try fixture.commit("upstream\n", to: "a.txt", in: path)
        try fixture.run("switch", "-q", "-c", branch, "main", in: path)
        try fixture.commit("topic\n", to: "a.txt", in: path)
        _ = try? fixture.run("rebase", usesApply ? "--apply" : "--merge", "upstream", in: path)
    }

    // Catches: a prefix strip that mangles slashed, non-ASCII or refs/heads-looking branch names
    @Test(arguments: ["topic/caf\u{e9}-1", "refs/heads/x", "a#b%41"])
    func theRebasingBranchKeepsItsExactName(branch: String) async throws {
        let repo = try fixture.repository()
        let path = try worktree("x", in: repo)
        try stopRebase(on: branch, in: path)

        #expect(try await git.list(in: repo).last?.rebasing == branch)
    }

    // Catches: only rebase-merge read, so a rebase on the apply backend folds the worktree away
    @Test func aRebaseOnTheApplyBackendKeepsItsBranch() async throws {
        let repo = try fixture.repository()
        let path = try worktree("x", in: repo)
        try conflict("topic", in: path, usesApply: true)
        #expect(try FileManager.default.fileExists(atPath: "\(gitFolder(of: path))/rebase-apply"))

        let listed = try #require(try await git.list(in: repo).last)

        #expect(listed.branch == nil && listed.rebasing == "topic" && !listed.isDetached)
    }

    // Catches: any rebase-apply folder read as a rebase, so a git am on a detached HEAD gets a branch
    @Test func aGitAmStoppedOnADetachedHeadStaysDetached() async throws {
        let repo = try fixture.repository()
        let path = try worktree("x", in: repo)
        try fixture.run("switch", "-q", "-c", "upstream", in: path)
        try fixture.commit("upstream\n", to: "a.txt", in: path)
        try fixture.run("switch", "-q", "-c", "topic", "main", in: path)
        try fixture.commit("topic\n", to: "a.txt", in: path)
        try fixture.write(fixture.run("format-patch", "-1", "--stdout", in: path), to: "p.patch", in: fixture.folder)
        try fixture.run("switch", "-q", "--detach", "upstream", in: path)
        _ = try? fixture.run("am", "\(fixture.folder)/p.patch", in: path)
        #expect(try FileManager.default.fileExists(atPath: "\(gitFolder(of: path))/rebase-apply"))

        let listed = try #require(try await git.list(in: repo).last)

        #expect(listed.rebasing == nil && listed.isDetached)
    }

    // Catches: a head-name that names no branch yielding an empty or bogus name that hides a detached worktree
    @Test(arguments: ["", "\n", "refs/tags/v1\n", "garbage"])
    func aHeadNameWithoutABranchLeavesTheWorktreeDetached(junk: String) async throws {
        let repo = try fixture.repository()
        let path = try worktree("x", in: repo)
        let state = try "\(gitFolder(of: path))/rebase-merge"
        try FileManager.default.createDirectory(atPath: state, withIntermediateDirectories: true)
        try junk.write(toFile: "\(state)/head-name", atomically: true, encoding: .utf8)

        let listed = try #require(try await git.list(in: repo).last)

        #expect(listed.rebasing == nil && listed.isDetached)
    }

    // Catches: rebasing set for a worktree that is on a branch, from a stale rebase folder
    @Test func aStaleRebaseFolderDoesNotChangeAWorktreeOnABranch() async throws {
        let repo = try fixture.repository()
        let path = try worktree("x", in: repo)
        try fixture.run("switch", "-q", "-c", "topic", in: path)
        let state = try "\(gitFolder(of: path))/rebase-merge"
        try FileManager.default.createDirectory(atPath: state, withIntermediateDirectories: true)
        try "refs/heads/other\n".write(toFile: "\(state)/head-name", atomically: true, encoding: .utf8)

        let listed = try #require(try await git.list(in: repo).last)

        #expect(listed.branch == "topic" && listed.rebasing == nil && !listed.isDetached)
    }

    // Catches: a gitdir path decoded as a URL, or trimmed wrongly, when the folders hold spaces, # and %
    @Test func aRelativeGitFileInAwkwardFoldersStillFindsItsRebase() async throws {
        let repo = "\(fixture.folder)/my repo #1 100%25"
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try fixture.run("init", "-q", "-b", "main", in: repo)
        try fixture.commit("one\n", to: "a.txt", in: repo)
        let path = "\(fixture.folder)/work trees/wt #2 %41"
        try fixture.run("-c", "worktree.useRelativePaths=true", "worktree", "add", "-q", "--detach", path, "main", in: repo)
        #expect(try String(contentsOfFile: "\(path)/.git", encoding: .utf8).hasPrefix("gitdir: ../"))
        try stopRebase(on: "feat", in: path)

        #expect(try await git.list(in: repo).last?.rebasing == "feat")
    }

    // Catches: a gitdir file without its final newline, or with CRLF, read as a path that does not exist
    @Test(arguments: ["", "\r\n"])
    func aGitFileEndingIsIgnoredWhenFindingTheRebase(ending: String) async throws {
        let repo = try fixture.repository()
        let path = try worktree("x", in: repo)
        try stopRebase(on: "feat", in: path)
        let text = try String(contentsOfFile: "\(path)/.git", encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        try (text + ending).write(toFile: "\(path)/.git", atomically: true, encoding: .utf8)

        #expect(try await git.list(in: repo).last?.rebasing == "feat")
    }

    // Catches: a missing folder or a dangling gitdir throwing out of list instead of reading as detached
    @Test func aMissingFolderOrDanglingGitFileReadsAsDetached() async throws {
        let repo = try fixture.repository()
        let gone = try worktree("gone", in: repo)
        let dangling = try worktree("dangling", in: repo)
        try FileManager.default.removeItem(atPath: gone)
        try "gitdir: ../nowhere/at/all\n".write(toFile: "\(dangling)/.git", atomically: true, encoding: .utf8)

        let listed = try await git.list(in: repo).filter { $0.path != repo }

        #expect(listed.count == 2 && listed.allSatisfy(\.isDetached))
    }

    // Catches: a Worktree decoded from a payload saved before rebasing existed
    @Test func aWorktreeSavedBeforeRebasingExistedStillDecodes() throws {
        let json = #"{"path":"/a","head":"abc","branch":null,"isPrunable":false,"isLocked":false}"#

        let decoded = try JSONDecoder().decode(Worktree.self, from: Data(json.utf8))

        #expect(decoded.rebasing == nil && decoded.isDetached)
    }
}
