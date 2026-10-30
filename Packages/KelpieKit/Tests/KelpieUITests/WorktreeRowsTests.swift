import KelpieCore
@testable import KelpieUI
import Testing

struct WorktreeRowsTests {
    private let head = "c8c2bc3ecbeef4417a58cf7bbce4d3d2fb37d6a2"

    @Test func theBaseRowNamesTheBranchOfTheProjectFolder() {
        let base = Worktree(path: "/work/app", head: head, branch: "main", isPrunable: false)

        #expect(RepositoryRows(base: base, worktrees: []).baseLabel == "main")
    }

    @Test func aDetachedBaseShowsItsShortCommitBecauseItHasNoBranch() {
        let base = Worktree(path: "/work/app", head: head, branch: nil, isPrunable: false)

        #expect(RepositoryRows(base: base, worktrees: []).baseLabel == "c8c2bc3")
    }

    @Test func aWorktreeRowShowsItsFolderAndTellsTheBranchOrTheCommit() {
        let detached = WorktreeRow(Worktree(path: "/w/app/acme-1-try-it", head: head, branch: nil, isPrunable: false), isMissing: false)
        let moved = WorktreeRow(Worktree(path: "/w/app/acme-1-try-it", head: head, branch: "ACME-2/other", isPrunable: false), isMissing: true)

        #expect(detached.name == "acme-1-try-it")
        #expect(detached.detail == "detached at c8c2bc3")
        #expect(moved.detail == "ACME-2/other")
        #expect(moved.isMissing)
    }
}
