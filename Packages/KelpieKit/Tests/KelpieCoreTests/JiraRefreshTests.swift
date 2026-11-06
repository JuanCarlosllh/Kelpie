import Foundation
@testable import KelpieCore
import Testing

struct JiraRefreshTests {
    private let now = ContinuousClock.now
    private let abc1 = JiraIssueKey("ABC-1")!
    private let abc2 = JiraIssueKey("ABC-2")!
    private let abc3 = JiraIssueKey("ABC-3")!

    private func issue(_ key: JiraIssueKey, status: String = "To Do") -> JiraIssue {
        JiraIssue(key: key, summary: "Summary of \(key)", typeName: "Task", typeIcon: nil, status: status, category: .toDo)
    }

    private func refresh(read keys: [JiraIssueKey]) -> JiraRefresh {
        var refresh = JiraRefresh()
        refresh.apply(Dictionary(uniqueKeysWithValues: keys.map { ($0, issue($0)) }), asked: keys, at: now)
        return refresh
    }

    @Test("unread keys are due, sorted, so a new branch is looked up at once")
    func unreadKeysAreDue() {
        let refresh = JiraRefresh()
        #expect(refresh.due([abc2, abc1], now: now) == [abc1, abc2])
    }

    @Test("a fresh key is not due until ten minutes pass, so Jira is not asked on every refresh")
    func ageDecidesDueness() {
        let refresh = refresh(read: [abc1])
        #expect(refresh.due([abc1], now: now + .seconds(599)).isEmpty)
        #expect(refresh.due([abc1], now: now + .seconds(600)) == [abc1])
    }

    @Test("a key Jira did not return counts as read, so a hidden issue is not asked again every refresh")
    func absentKeysGetAReadTime() {
        var refresh = JiraRefresh()
        refresh.apply([abc1: issue(abc1)], asked: [abc1, abc2], at: now)
        #expect(refresh.due([abc1, abc2], now: now + .seconds(10)).isEmpty)
        #expect(refresh.issues[abc2] == nil)
    }

    @Test("an asked key that is now absent loses its old issue, so a lost permission hides it")
    func absentKeyDropsOldIssue() {
        var refresh = refresh(read: [abc1, abc2])
        refresh.apply([abc2: issue(abc2, status: "Done")], asked: [abc1, abc2], at: now + .seconds(700))
        #expect(refresh.issues[abc1] == nil)
        #expect(refresh.issues[abc2]?.status == "Done")
    }

    @Test("an unasked key keeps its issue and read time")
    func unaskedKeysSurvive() {
        var refresh = refresh(read: [abc1])
        refresh.apply([abc2: issue(abc2)], asked: [abc2], at: now + .seconds(100))
        #expect(refresh.issues[abc1] != nil)
        #expect(refresh.due([abc1], now: now + .seconds(600)) == [abc1])
    }

    @Test("a failure keeps the issues and blocks asking, so an outage does not blank the sidebar")
    func failureKeepsIssues() {
        var refresh = refresh(read: [abc1])
        refresh.fail(.unreachable, at: now + .seconds(700))
        #expect(refresh.issues[abc1] != nil)
        #expect(refresh.due([abc1, abc2], now: now + .seconds(701)).isEmpty)
    }

    @Test("a failure reports an error once, and a different one again")
    func errorReportedOnce() {
        var refresh = JiraRefresh()
        let first = refresh.fail(.unreachable, at: now)
        let repeated = refresh.fail(.unreachable, at: now)
        let different = refresh.fail(.timedOut, at: now)
        #expect(first)
        #expect(!repeated)
        #expect(different)
        #expect(refresh.lastError == .timedOut)
    }

    @Test("backoff doubles from 2 minutes and stops at 10", arguments: [
        (0, 120), (1, 240), (2, 480), (3, 600), (4, 600),
    ])
    func backoffSteps(earlierFailures: Int, seconds: Int) {
        var refresh = JiraRefresh()
        for _ in 0 ..< earlierFailures {
            refresh.fail(.unreachable, at: now)
        }
        refresh.fail(.unreachable, at: now)
        #expect(refresh.due([abc1], now: now + .seconds(seconds - 1)).isEmpty)
        #expect(refresh.due([abc1], now: now + .seconds(seconds)) == [abc1])
    }

    @Test("Retry-After replaces the backoff, longer or shorter")
    func retryAfterOverrides() {
        var refresh = JiraRefresh()
        refresh.fail(.rateLimited(retryAfter: .seconds(30)), at: now)
        #expect(refresh.due([abc1], now: now + .seconds(29)).isEmpty)
        #expect(refresh.due([abc1], now: now + .seconds(30)) == [abc1])
        refresh.fail(.rateLimited(retryAfter: .seconds(3600)), at: now)
        #expect(refresh.due([abc1], now: now + .seconds(3599)).isEmpty)
        #expect(refresh.due([abc1], now: now + .seconds(3600)) == [abc1])
    }

    @Test("rate limited without Retry-After uses the backoff")
    func rateLimitedWithoutHeader() {
        var refresh = JiraRefresh()
        refresh.fail(.rateLimited(retryAfter: nil), at: now)
        #expect(refresh.due([abc1], now: now + .seconds(119)).isEmpty)
        #expect(refresh.due([abc1], now: now + .seconds(120)) == [abc1])
    }

    @Test("a success clears the error and restarts the backoff at 2 minutes")
    func successResets() {
        var refresh = JiraRefresh()
        refresh.fail(.unreachable, at: now)
        refresh.fail(.unreachable, at: now)
        refresh.apply([abc1: issue(abc1)], asked: [abc1], at: now)
        #expect(refresh.lastError == nil)
        #expect(refresh.due([abc2], now: now) == [abc2])
        refresh.fail(.unreachable, at: now)
        #expect(refresh.due([abc2], now: now + .seconds(119)).isEmpty)
        #expect(refresh.due([abc2], now: now + .seconds(120)) == [abc2])
    }

    @Test("keep(only:) prunes issues and read times of keys no branch holds")
    func keepPrunes() {
        var refresh = refresh(read: [abc1, abc2])
        refresh.keep(only: [abc1])
        #expect(Set(refresh.issues.keys) == [abc1])
        #expect(refresh.due([abc2], now: now) == [abc2])
        #expect(refresh.due([abc1], now: now).isEmpty)
    }

    @Test("a branch takes the first candidate that resolved, not just the first candidate")
    func firstResolvedCandidateWins() {
        let refresh = refresh(read: [abc2, abc3])
        #expect(refresh.issue(forBranch: "ABC-1/ABC-2-ABC-3")?.key == abc2)
        #expect(refresh.issue(forBranch: "main") == nil)
    }

    @Test("credentials never print the token")
    func credentialsHideToken() {
        let credentials = JiraCredentials(site: "acme.atlassian.net", email: "me@acme.com", token: "s3cret")
        #expect(!"\(credentials)".contains("s3cret"))
        #expect(!String(reflecting: credentials).contains("s3cret"))
        #expect("\(credentials)" == "me@acme.com at acme.atlassian.net")
        var dumped = ""
        dump(credentials, to: &dumped)
        #expect(!dumped.contains("s3cret"))
    }

    @Test("status categories map Jira's keys", arguments: [
        ("new", IssueStatusCategory.toDo), ("indeterminate", .inProgress), ("done", .done), ("other", .unknown),
    ])
    func categoryKeys(key: String, expected: IssueStatusCategory) {
        #expect(IssueStatusCategory(key: key) == expected)
    }

    // Catches: a late success of a request started before a 429 clears the Retry-After block, so the next refresh asks inside the window Jira named
    @Test("a success from an older request does not end a Retry-After block")
    func olderSuccessKeepsRetryAfterBlock() {
        var refresh = JiraRefresh()
        refresh.fail(.rateLimited(retryAfter: .seconds(60)), at: now)
        refresh.apply([abc1: issue(abc1)], asked: [abc1], at: now + .seconds(1))
        #expect(refresh.due([abc2], now: now + .seconds(2)).isEmpty)
        #expect(refresh.due([abc2], now: now + .seconds(60)) == [abc2])
    }

    // Catches: the same rate limit with a counting-down Retry-After is reported as a new error each time
    @Test("the same rate limit with another Retry-After is not a new error")
    func rateLimitIsReportedOnce() {
        var refresh = JiraRefresh()
        let first = refresh.fail(.rateLimited(retryAfter: .seconds(30)), at: now)
        let again = refresh.fail(.rateLimited(retryAfter: .seconds(28)), at: now + .seconds(30))
        #expect(first)
        #expect(!again)
    }

    // Catches: a Retry-After failure advances the doubling, so the next plain failure skips a step
    @Test("a Retry-After failure does not advance the backoff steps")
    func retryAfterKeepsBackoffStep() {
        var refresh = JiraRefresh()
        refresh.fail(.rateLimited(retryAfter: .seconds(10)), at: now)
        refresh.fail(.unreachable, at: now + .seconds(10))
        #expect(refresh.due([abc1], now: now + .seconds(10 + 119)).isEmpty)
        #expect(refresh.due([abc1], now: now + .seconds(10 + 120)) == [abc1])
    }

    // Catches: a failure marks an expired key as read, so it is never asked again after the block
    @Test("an expired key is due again after a failure block ends")
    func expiredKeyStaysDueThroughFailure() {
        var refresh = refresh(read: [abc1])
        refresh.fail(.timedOut, at: now + .seconds(700))
        #expect(refresh.due([abc1, abc2], now: now + .seconds(819)).isEmpty)
        #expect(refresh.due([abc1, abc2], now: now + .seconds(820)) == [abc1, abc2])
    }
}

extension JiraRefreshTests {
    // Catches: the rename changes the raw values, so saved layouts and the socket's state read a different word
    @Test
    func rawValuesKeepTheWordsTheStateAlreadyUses() throws {
        #expect(IssueStatusCategory.toDo.rawValue == "toDo")
        #expect(IssueStatusCategory.inProgress.rawValue == "inProgress")
        #expect(IssueStatusCategory.done.rawValue == "done")
        #expect(IssueStatusCategory.unknown.rawValue == "unknown")
        #expect(try JSONDecoder().decode(IssueStatusCategory.self, from: Data("\"inProgress\"".utf8)) == .inProgress)
    }

    // Catches: a category key Jira writes in another case or adds later reads as a real category
    @Test(arguments: [
        ("new", IssueStatusCategory.toDo),
        ("indeterminate", .inProgress),
        ("done", .done),
        ("NEW", .unknown),
        ("Done", .unknown),
        ("", .unknown),
        ("undefined", .unknown),
        (" done", .unknown),
    ])
    func jiraKeysMapToCategories(_ key: String, _ expected: IssueStatusCategory) {
        #expect(IssueStatusCategory(key: key) == expected)
    }

    // Catches: the snapshot the socket reports names the category with the new type's Swift case name instead of the old word
    @Test
    func snapshotEncodesTheCategoryWord() throws {
        let issue = try JiraIssue(
            key: #require(JiraIssueKey("ACME-1")),
            summary: "S",
            typeName: "Bug",
            typeIcon: nil,
            status: "In Progress",
            category: .inProgress,
        )
        let data = try JSONEncoder().encode(JiraIssueSnapshot(issue, url: nil))
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("\"statusCategory\":\"inProgress\""))
    }
}
