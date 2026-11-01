import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

private func activity(_ id: String) -> PullRequestActivity {
    PullRequestActivity(id: id, checks: [], moreChecks: 0, reviews: [], requested: ["platform"], threads: [], hasMoreThreads: false)
}

@MainActor
struct PullRequestPanelTests {
    private let app = ProjectID(rawValue: 1)
    private let plain = ProjectID(rawValue: 2)
    private let feature = "/w/app/feature"
    private let start = ContinuousClock.now

    private var workspace: Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.add(folder: "/work/notes")
        workspace.update([
            Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false),
            Worktree(path: feature, head: "abc1234", branch: "ACME-1/feature", isPrunable: false),
            Worktree(path: "/w/app/detached", head: "abc1234", branch: nil, isPrunable: false),
        ], of: app)
        return workspace
    }

    private func sidebar(_ found: [String: PullRequest], asked: Set<String>, error: PullRequestError? = nil) -> PullRequestRefresh {
        var refresh = PullRequestRefresh()
        _ = refresh.apply(found, branches: asked, at: start)
        if let error { _ = refresh.fail(error, branches: asked, at: start + .seconds(15)) }
        return refresh
    }

    private func panel(
        _ space: Space,
        sidebar refresh: PullRequestRefresh? = nil,
        activities: PullRequestActivityRefresh = PullRequestActivityRefresh(),
    ) -> PullRequestPanel {
        PullRequestPanel.resolve(space, in: workspace, sidebar: { $0 == app ? refresh : nil }, activities: activities)
    }

    @Test func theScratchpadHasNoPullRequest() {
        #expect(panel(.scratchpad) == .absent(.scratchpad))
    }

    @Test func aSpaceOffABranchHasNone() {
        #expect(panel(.worktree("/w/app/detached"), sidebar: sidebar([:], asked: ["main"])) == .absent(.noBranch))
        #expect(panel(.project(plain)) == .absent(.noBranch))
    }

    /// Before the sidebar asked about a branch, saying it has no pull request would be a guess.
    @Test func aBranchNotAskedYetIsLooking() {
        #expect(panel(.worktree(feature)) == .absent(.looking))
        #expect(panel(.worktree(feature), sidebar: sidebar([:], asked: ["main"])) == .absent(.looking))
    }

    @Test func anAskedBranchWithoutAPullRequestSaysSo() {
        #expect(panel(.worktree(feature), sidebar: sidebar([:], asked: ["main", "ACME-1/feature"])) == .absent(.noPullRequest))
    }

    /// A signed-out gh must not read as a branch without a pull request.
    @Test func aSidebarErrorExplainsTheMissingPullRequest() {
        let refresh = sidebar([:], asked: ["ACME-1/feature"], error: .notAuthenticated)

        #expect(panel(.worktree(feature), sidebar: refresh) == .absent(.unavailable(.notAuthenticated)))
    }

    @Test func aPullRequestTheSidebarStillHoldsShowsDespiteALaterError() {
        let refresh = sidebar(["ACME-1/feature": pullRequest(7)], asked: ["ACME-1/feature"], error: .timedOut)

        #expect(panel(.worktree(feature), sidebar: refresh) == .shown(pullRequest(7), activity: nil, problem: nil))
    }

    /// A reply for another space's pull request must never draw here.
    @Test func onlyThisPullRequestsActivityShows() {
        var activities = PullRequestActivityRefresh()
        activities.apply(activity("PR_9"), at: start)

        let shown = panel(.worktree(feature), sidebar: sidebar(["ACME-1/feature": pullRequest(7)], asked: ["ACME-1/feature"]), activities: activities)

        #expect(shown == .shown(pullRequest(7), activity: nil, problem: nil))
    }

    @Test func aFailedRefreshShowsBesideTheLastActivity() {
        var activities = PullRequestActivityRefresh()
        activities.apply(activity("PR_7"), at: start)
        _ = activities.fail(.timedOut, of: "PR_7", at: start + .seconds(20))

        let shown = panel(.worktree(feature), sidebar: sidebar(["ACME-1/feature": pullRequest(7)], asked: ["ACME-1/feature"]), activities: activities)

        #expect(shown == .shown(pullRequest(7), activity: activity("PR_7"), problem: .timedOut))
    }

    @Test func theBaseOfAProjectShowsThePullRequestOfItsBranch() {
        let shown = panel(.project(app), sidebar: sidebar(["main": pullRequest(1)], asked: ["main"]))

        #expect(shown == .shown(pullRequest(1), activity: nil, problem: nil))
    }

    @Test func aSnapshotOfAnAbsenceCarriesItsReasonAndSentence() {
        let snapshot = PullRequestPanel.absent(.unavailable(.ghMissing)).snapshot(of: .worktree(feature))

        #expect(snapshot.space == feature)
        #expect(snapshot.absence == "unavailable")
        #expect(snapshot.message == "gh is not installed")
        #expect(snapshot.number == nil && !snapshot.isLoading)
    }

    @Test func aSnapshotOfAPullRequestWithoutActivityIsLoading() {
        let loading = PullRequestPanel.shown(pullRequest(7), activity: nil, problem: nil).snapshot(of: .worktree(feature))
        let loaded = PullRequestPanel.shown(pullRequest(7), activity: activity("PR_7"), problem: .timedOut).snapshot(of: .worktree(feature))

        #expect(loading.id == "PR_7" && loading.number == 7 && loading.isLoading && loading.absence == nil)
        #expect(!loaded.isLoading && loaded.activity == activity("PR_7") && loaded.problem == "gh did not answer in time")
    }
}
