import Foundation
import KelpieCore
import Testing

private func pullRequest(_ number: Int, updatedAt: TimeInterval = 0, mergeState: MergeStateStatus = .blocked) -> PullRequest {
    PullRequest(
        id: "PR_\(number)",
        number: number,
        title: "t",
        url: URL(string: "https://github.com/o/r/pull/\(number)")!,
        state: .open,
        isDraft: false,
        updatedAt: Date(timeIntervalSince1970: updatedAt),
        mergeable: .mergeable,
        mergeState: mergeState,
        checks: .success,
        details: PullRequestDetails(repository: "o/r", baseBranch: "main", author: "ana", reviewDecision: nil, additions: 1, deletions: 0, checkCounts: nil),
    )
}

struct PullRequestRefreshTests {
    private let start = ContinuousClock.now
    private let tally = ReviewThreadTally(unresolved: 1, unresolvedByBots: 1)

    @Test func aProjectNeverAskedIsDue() {
        #expect(PullRequestRefresh().isDue(branches: ["main"], now: start))
    }

    @Test func theSameBranchesAreAskedAgainOnlyAfterTheMinimumAge() {
        var refresh = PullRequestRefresh()
        _ = refresh.apply([:], branches: ["main"], at: start)

        #expect(!refresh.isDue(branches: ["main"], now: start + .seconds(14)))
        #expect(refresh.isDue(branches: ["main"], now: start + PullRequestRefresh.minimumAge))
    }

    /// A branch switched in a worktree should show its pull request at once.
    @Test func aChangedBranchIsDueAtOnce() {
        var refresh = PullRequestRefresh()
        _ = refresh.apply([:], branches: ["main"], at: start)

        #expect(refresh.isDue(branches: ["main", "feature"], now: start + .seconds(1)))
    }

    @Test func aNewWorkerPrefixIsDueAtOnce() {
        var refresh = PullRequestRefresh()
        _ = refresh.apply([:], branches: ["main"], prefixes: ["ACME-7/"], at: start)

        #expect(!refresh.isDue(branches: ["main"], prefixes: ["ACME-7/"], now: start + .seconds(1)))
        #expect(refresh.isDue(branches: ["main"], prefixes: ["ACME-7/", "ACME-8/"], now: start + .seconds(1)))
    }

    @Test func onlyPullRequestsThatReadThreadsAskForThem() {
        var refresh = PullRequestRefresh()

        let needing = refresh.apply(["a": pullRequest(1), "b": pullRequest(2, mergeState: .clean)], branches: ["a", "b"], at: start)

        #expect(needing == ["PR_1"])
    }

    @Test func threadsCarryOverWhileThePullRequestIsUnchangedAndRecent() {
        var refresh = PullRequestRefresh()
        _ = refresh.apply(["a": pullRequest(1)], branches: ["a"], at: start)
        refresh.apply(threads: ["PR_1": tally], at: start)

        let needing = refresh.apply(["a": pullRequest(1)], branches: ["a"], at: start + .seconds(60))

        #expect(needing.isEmpty)
        #expect(refresh.pullRequests["a"]?.threads == tally)
        #expect(refresh.pullRequests["a"]?.status == .botComments)
    }

    @Test func threadsAreAskedAgainWhenThePullRequestChanged() {
        var refresh = PullRequestRefresh()
        _ = refresh.apply(["a": pullRequest(1)], branches: ["a"], at: start)
        refresh.apply(threads: ["PR_1": tally], at: start)

        let needing = refresh.apply(["a": pullRequest(1, updatedAt: 5)], branches: ["a"], at: start + .seconds(60))

        #expect(needing == ["PR_1"])
        #expect(refresh.pullRequests["a"]?.threads == nil)
    }

    /// Resolving a thread need not touch the pull request, so old threads are asked again after a while.
    @Test func threadsAreAskedAgainAfterTheirAge() {
        var refresh = PullRequestRefresh()
        _ = refresh.apply(["a": pullRequest(1)], branches: ["a"], at: start)
        refresh.apply(threads: ["PR_1": tally], at: start)

        let needing = refresh.apply(["a": pullRequest(1)], branches: ["a"], at: start + PullRequestRefresh.threadAge)

        #expect(needing == ["PR_1"])
    }

    @Test func aFailedFetchKeepsTheLastResults() {
        var refresh = PullRequestRefresh()
        _ = refresh.apply(["a": pullRequest(1)], branches: ["a"], at: start)

        _ = refresh.fail(.timedOut, branches: ["a"], at: start + .seconds(60))

        #expect(refresh.pullRequests["a"]?.number == 1)
    }

    /// The poll would log the same failure every minute, so only a change of error is worth a line.
    @Test func aFailureIsReportedOnlyWhenItChanges() {
        var refresh = PullRequestRefresh()

        let first = refresh.fail(.ghMissing, branches: ["a"], at: start)
        let repeated = refresh.fail(.ghMissing, branches: ["a"], at: start + .seconds(60))
        let changed = refresh.fail(.notAuthenticated, branches: ["a"], at: start + .seconds(120))
        _ = refresh.apply([:], branches: ["a"], at: start + .seconds(180))
        let afterRecovery = refresh.fail(.notAuthenticated, branches: ["a"], at: start + .seconds(240))

        #expect(first && !repeated && changed && afterRecovery)
    }

    /// A missing gh fails fast, but focusing the window must not spawn it every time.
    @Test func aFailedFetchStillWaitsTheMinimumAge() {
        var refresh = PullRequestRefresh()
        _ = refresh.fail(.ghMissing, branches: ["a"], at: start)

        #expect(!refresh.isDue(branches: ["a"], now: start + .seconds(5)))
    }

    /// The inspector says gh is signed out instead of claiming the branch has no pull request.
    @Test func theLastErrorLastsUntilTheNextAnswer() {
        var refresh = PullRequestRefresh()

        _ = refresh.fail(.notAuthenticated, branches: ["a"], at: start)
        #expect(refresh.lastError == .notAuthenticated)

        _ = refresh.apply([:], branches: ["a"], at: start + .seconds(15))
        #expect(refresh.lastError == nil)
    }

    /// Before the first answer about a branch, no pull request is not known yet.
    @Test func onlyBranchesOfTheLastRequestCountAsAsked() {
        var refresh = PullRequestRefresh()
        #expect(!refresh.hasAsked("a"))

        _ = refresh.apply([:], branches: ["a"], at: start)
        #expect(refresh.hasAsked("a"))
        #expect(!refresh.hasAsked("b"))

        _ = refresh.fail(.timedOut, branches: ["b"], at: start + .seconds(15))
        #expect(refresh.hasAsked("b"))
    }

    @Test func aPullRequestThatLeftItsBranchDropsOut() {
        var refresh = PullRequestRefresh()
        _ = refresh.apply(["a": pullRequest(1), "b": pullRequest(2)], branches: ["a", "b"], at: start)

        _ = refresh.apply(["b": pullRequest(2)], branches: ["b"], at: start + .seconds(60))

        #expect(refresh.pullRequests.keys.sorted() == ["b"])
    }
}
