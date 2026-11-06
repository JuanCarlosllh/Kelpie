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

    // Catches: detached worktrees mixed among the branches, so the Detached row would not close the project's list
    @Test func detachedWorktreesComeAfterTheBranchesAndEachKindKeepsGitsOrder() {
        let base = Worktree(path: "/work/app", head: head, branch: "main", isPrunable: false)
        let branches: [(String, String?)] = [("d1", nil), ("b1", "b1"), ("d2", nil), ("b2", "b2")]
        let listed = branches.map { name, branch in
            WorktreeRow(Worktree(path: "/w/app/\(name)", head: head, branch: branch, isPrunable: false), isMissing: false)
        }

        let rows = RepositoryRows(base: base, worktrees: listed).worktrees

        #expect(rows.map(\.name) == ["b1", "b2", "d1", "d2"])
        #expect(rows.map(\.isDetached) == [false, false, true, true])
    }

    // Catches: a rebase shown as a bare commit, so the user cannot tell which branch the agent is rebasing
    @Test func aRebasingWorktreeStaysAmongTheBranchesAndNamesItsBranch() {
        let base = Worktree(path: "/work/app", head: head, branch: "main", isPrunable: false)
        let detached = WorktreeRow(Worktree(path: "/w/app/d", head: head, branch: nil, isPrunable: false), isMissing: false)
        let rebasing = WorktreeRow(Worktree(path: "/w/app/r", head: head, branch: nil, rebasing: "feat", isPrunable: false), isMissing: false)

        #expect(rebasing.detail == "rebasing feat")
        #expect(!rebasing.isDetached)
        #expect(RepositoryRows(base: base, worktrees: [detached, rebasing]).worktrees.map(\.name) == ["r", "d"])
    }

    @Test func aWorktreeRowCarriesThePullRequestOfItsBranch() {
        let found = ["ACME-2/other": pullRequest(2), "main": pullRequest(1)]

        let row = WorktreeRow(Worktree(path: "/w/app/acme-2", head: head, branch: "ACME-2/other", isPrunable: false), isMissing: false, pullRequests: found)

        #expect(row.pullRequest == pullRequest(2))
    }

    /// GitHub keys pull requests by branch, and a detached checkout has none, even at the head of one.
    @Test func aDetachedWorktreeHasNoPullRequest() {
        let row = WorktreeRow(
            Worktree(path: "/w/app/try-it", head: head, branch: nil, isPrunable: false),
            isMissing: false,
            pullRequests: ["main": pullRequest(1)],
        )

        #expect(row.pullRequest == nil)
    }

    @Test func theBaseRowCarriesThePullRequestOfTheProjectBranch() {
        let base = Worktree(path: "/work/app", head: head, branch: "main", isPrunable: false)

        #expect(RepositoryRows(base: base, worktrees: [], pullRequests: ["main": pullRequest(1)]).basePullRequest == pullRequest(1))
        #expect(RepositoryRows(base: base, worktrees: [], pullRequests: ["other": pullRequest(1)]).basePullRequest == nil)
    }
}

@MainActor
struct DetachedWorktreeOrderTests {
    private let base = Worktree(path: "/w/base", head: "aaaaaaaa", branch: "main", isPrunable: false)

    private func wt(_ name: String, branch: String? = nil, rebasing: String? = nil, head: String = "0123456789abcdef", prunable: Bool = false) -> Worktree {
        Worktree(path: "/w/\(name)", head: head, branch: branch, rebasing: rebasing, isPrunable: prunable)
    }

    private func rows(_ list: [Worktree]) -> [WorktreeRow] {
        list.map { WorktreeRow($0, isMissing: false) }
    }

    private func model(_ list: [Worktree]) -> WorkspaceModel {
        let model = WorkspaceModel()
        let id = ProjectID(rawValue: 1)
        model.projects = [Project(id: id, name: "app", folder: "/w/base")]
        model.repositories[id] = RepositoryRows(base: base, worktrees: rows(list))
        return model
    }

    @Test("Catches: a partition that sorts by name or reverses instead of keeping git order inside each kind")
    func interleavedKeepsGitOrderInEachKind() {
        let list = [wt("d1"), wt("b2", branch: "zeta"), wt("d2"), wt("b1", branch: "alpha"), wt("d3"), wt("r1", rebasing: "mid")]
        let paths = RepositoryRows(base: base, worktrees: rows(list)).worktrees.map(\.path)
        #expect(paths == ["/w/b2", "/w/b1", "/w/r1", "/w/d1", "/w/d2", "/w/d3"])
    }

    @Test("Catches: a missing detached worktree that jumps back ahead of the branches")
    func missingDetachedStillLast() {
        let list = [wt("gone", prunable: true), wt("b", branch: "main2")]
        let built = list.map { WorktreeRow($0, isMissing: $0.isPrunable) }
        #expect(RepositoryRows(base: base, worktrees: built).worktrees.map(\.path) == ["/w/b", "/w/gone"])
    }

    @Test("Catches: empty and detached-only lists crashing or dropping rows")
    func degenerateLists() {
        #expect(RepositoryRows(base: base, worktrees: []).worktrees.isEmpty)
        #expect(RepositoryRows(base: base, worktrees: rows([wt("a"), wt("b")])).worktrees.map(\.path) == ["/w/a", "/w/b"])
    }

    @Test("Catches: a branch hidden by the rebasing label, or a slash lost from a rebased branch, or a short head crashing")
    func checkoutText() {
        #expect(wt("a", branch: "main", rebasing: "other").checkout == "main")
        #expect(wt("a", rebasing: "ACME-1/fix-it").checkout == "rebasing ACME-1/fix-it")
        #expect(wt("a", head: "abc").checkout == "detached at abc")
        #expect(wt("a", head: "0123456789").checkout == "detached at 0123456")
    }

    @Test("Catches: state.sidebarGroups and spaceFacts keeping git order while the rows show detached last")
    func spacesFollowTheShownOrder() {
        let model = model([wt("d"), wt("b", branch: "feat")])
        let id = ProjectID(rawValue: 1)
        let expected: [Space] = [.project(id), .worktree("/w/b"), .worktree("/w/d")]
        #expect(model.spaces(of: id) == expected)
        #expect(model.spaceFacts.map(\.space) == expected)
        #expect(model.sidebarGroups.map(\.spaces) == [["1", "/w/b", "/w/d"]])
        model.groupBy = .none
        #expect(model.sidebarGroups.map(\.spaces) == [["1", "/w/b", "/w/d"]])
    }

    @Test("Catches: sidebar rows and keyboard stops ordering detached before branches")
    func sidebarRowsMatchSpaces() {
        let model = model([wt("d"), wt("b", branch: "feat")])
        let stops = SidebarRow.stops(in: SidebarRow.rows(for: model, collapsed: [])).map(\.space)
        #expect(stops == [.scratchpad, .project(ProjectID(rawValue: 1)), .worktree("/w/b"), .worktree("/w/d")])
    }
}
