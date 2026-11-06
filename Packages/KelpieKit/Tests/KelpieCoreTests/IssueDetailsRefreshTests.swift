import Foundation
import KelpieCore
import Testing

struct IssueDetailsRefreshTests {
    private let start = ContinuousClock.now
    private let issue = IssueReference(tracker: "jira", key: "ACME-1")
    private let details = IssueDetails(summary: IssueSummary(
        key: "ACME-1", title: "A", status: IssueStatus(name: "To Do", category: .toDo), typeName: nil, typeIcon: nil, url: nil,
    ))

    @Test func anIssueIsAskedAgainOnlyAfterAMinute() {
        var refresh = IssueDetailsRefresh()
        #expect(refresh.isDue(issue, now: start))
        refresh.apply(details, of: issue, at: start)
        #expect(!refresh.isDue(issue, now: start + .seconds(59)))
        #expect(refresh.isDue(issue, now: start + .seconds(60)))
    }

    @Test func aFailureKeepsTheLastDetailsAndIsReportedOnce() {
        var refresh = IssueDetailsRefresh()
        refresh.apply(details, of: issue, at: start)
        let first = refresh.fail(IssueError("down"), of: issue, at: start + .seconds(60))
        let again = refresh.fail(IssueError("down"), of: issue, at: start + .seconds(120))
        #expect(first && !again)
        #expect(refresh.details[issue] == details && refresh.errors[issue] == IssueError("down"))
        refresh.apply(details, of: issue, at: start + .seconds(180))
        #expect(refresh.errors[issue] == nil)
    }

    @Test func aRateLimitWaitsAsLongAsTheTrackerAsks() {
        var refresh = IssueDetailsRefresh()
        refresh.fail(IssueError("slow down", retryAfter: .seconds(300)), of: issue, at: start)
        #expect(!refresh.isDue(issue, now: start + .seconds(299)))
        #expect(refresh.isDue(issue, now: start + .seconds(300)))
    }

    @Test func goneIssuesAreForgotten() {
        var refresh = IssueDetailsRefresh()
        refresh.apply(details, of: issue, at: start)
        refresh.keep(only: [])
        #expect(refresh.details.isEmpty && refresh.isDue(issue, now: start))
    }
}

extension IssueDetailsRefreshTests {
    // Catches: a failure with a short Retry-After shortens the minute, so a failing tracker is asked again within seconds
    @Test func aShortRetryAfterStillWaitsAMinuteAndKeepsTheDetails() {
        var refresh = IssueDetailsRefresh()
        refresh.apply(details, of: issue, at: start)
        refresh.fail(IssueError("busy", retryAfter: .seconds(5)), of: issue, at: start + .seconds(61))
        #expect(refresh.details[issue] == details)
        #expect(!refresh.isDue(issue, now: start + .seconds(61) + .seconds(59)))
        #expect(refresh.isDue(issue, now: start + .seconds(61) + .seconds(60)))
    }
}
