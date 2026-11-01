import KelpieCore
import Testing

private func activity(_ id: String, checks: Int = 0) -> PullRequestActivity {
    PullRequestActivity(
        id: id,
        checks: (0 ..< checks).map { PullRequestCheck(id: "C\($0)", name: "c\($0)", outcome: .passed, isRequired: false, detailsURL: nil, pageURL: nil) },
        moreChecks: 0,
        reviews: [],
        requested: [],
        threads: [],
        hasMoreThreads: false,
    )
}

struct PullRequestActivityRefreshTests {
    private let start = ContinuousClock.now

    @Test func aPullRequestNeverAskedIsDue() {
        #expect(PullRequestActivityRefresh().isDue("PR_1", now: start))
    }

    @Test func theSamePullRequestIsAskedAgainOnlyAfterTheMinimumAge() {
        var refresh = PullRequestActivityRefresh()
        refresh.apply(activity("PR_1"), at: start)

        #expect(!refresh.isDue("PR_1", now: start + .seconds(14)))
        #expect(refresh.isDue("PR_1", now: start + PullRequestRefresh.minimumAge))
    }

    /// Switching to another space shows its pull request at once.
    @Test func anotherPullRequestIsDueAtOnce() {
        var refresh = PullRequestActivityRefresh()
        refresh.apply(activity("PR_1"), at: start)

        #expect(refresh.isDue("PR_2", now: start + .seconds(1)))
    }

    /// A failed refresh says why but keeps what the user already saw.
    @Test func aFailureKeepsTheLastActivityAndWaitsTheMinimumAge() {
        var refresh = PullRequestActivityRefresh()
        refresh.apply(activity("PR_1", checks: 2), at: start)

        _ = refresh.fail(.timedOut, of: "PR_1", at: start + .seconds(20))

        #expect(refresh.activities["PR_1"] == activity("PR_1", checks: 2))
        #expect(refresh.errors["PR_1"] == .timedOut)
        #expect(!refresh.isDue("PR_1", now: start + .seconds(30)))
    }

    @Test func theSameErrorIsReportedOnceAndANewOneAgain() {
        var refresh = PullRequestActivityRefresh()

        let first = refresh.fail(.timedOut, of: "PR_1", at: start)
        let repeated = refresh.fail(.timedOut, of: "PR_1", at: start + .seconds(15))
        let changed = refresh.fail(.notAuthenticated, of: "PR_1", at: start + .seconds(30))

        #expect(first && !repeated && changed)
    }

    @Test func anAnswerClearsTheError() {
        var refresh = PullRequestActivityRefresh()
        _ = refresh.fail(.timedOut, of: "PR_1", at: start)

        refresh.apply(activity("PR_1"), at: start + .seconds(15))

        #expect(refresh.errors["PR_1"] == nil)
    }

    @Test func keepingOnlyTheSidebarsPullRequestsDropsTheRest() {
        var refresh = PullRequestActivityRefresh()
        refresh.apply(activity("PR_1"), at: start)
        refresh.apply(activity("PR_2"), at: start)
        _ = refresh.fail(.timedOut, of: "PR_2", at: start)

        refresh.keep(only: ["PR_1"])

        #expect(Set(refresh.activities.keys) == ["PR_1"])
        #expect(refresh.errors.isEmpty)
        #expect(refresh.isDue("PR_2", now: start + .seconds(1)))
    }

    /// A reply that lands after its pull request left the sidebar must not come back as a stale entry.
    @Test func aLateReplyForADroppedPullRequestIsNotStored() {
        var refresh = PullRequestActivityRefresh()
        refresh.keep(only: ["PR_1"])

        refresh.apply(activity("PR_2"), at: start)
        let reported = refresh.fail(.timedOut, of: "PR_2", at: start)

        #expect(refresh.activities["PR_2"] == nil)
        #expect(!reported)
        #expect(refresh.errors["PR_2"] == nil)
    }
}
