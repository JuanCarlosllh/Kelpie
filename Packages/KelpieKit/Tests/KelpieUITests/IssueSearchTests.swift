import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct IssueSearchTests {
    private static let bugIcon = URL(string: "https://acme.atlassian.net/images/bug.svg")

    private let finder = RecordingJira()
    private let secrets = CountedSecrets()
    private let activity = Activity()
    private let tasks: JiraTasks

    init() async {
        tasks = JiraTasks(finder: finder, secrets: secrets)
        secrets.keep("tok-1", for: "me@acme.com@acme.atlassian.net")
        await finder.know([
            Self.issue("ACME-1", "Fix the login page"),
            Self.issue("ACME-2", "Rotate the login keys"),
            Self.issue("OPS-7", "Upgrade the database"),
        ])
        tasks.configure(Self.account())
    }

    private nonisolated static func account(site: String? = "acme.atlassian.net", email: String? = "me@acme.com") -> JiraAccount {
        var stored: [SettingKey: SettingValue] = [:]
        if let site { stored["jira.site"] = .string(site) }
        if let email { stored["jira.email"] = .string(email) }
        return JiraAccount(values: SettingValues(stored: stored))
    }

    private static func issue(_ key: String, _ summary: String) -> JiraIssue {
        JiraIssue(key: JiraIssueKey(key)!, summary: summary, typeName: "Bug", typeIcon: bugIcon, status: "In Progress", category: .inProgress)
    }

    private func search(settle: Duration = .milliseconds(10)) -> IssueSearch {
        IssueSearch(tracker: tasks, settle: settle, isActive: { [activity] in activity.isActive }, activation: { [activity] in await activity.next() })
    }

    private func settle(until condition: () async -> Bool) async {
        for _ in 0 ..< 100 where await !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    // Catches: a suggestion without the status or icon the row shows, or a branch named another way than a pasted link
    @Test func aMatchComesBackWithItsKeySummaryTypeStatusAndBranch() async throws {
        let result = await search().search("login")

        let found = try #require(try result?.get())
        #expect(found.map(\.issue.key) == ["ACME-1", "ACME-2"])
        let first = try #require(found.first)
        #expect(first.issue.title == "Fix the login page")
        #expect(first.issue.status == IssueStatus(name: "In Progress", category: .inProgress))
        #expect(first.issue.typeName == "Bug")
        #expect(first.issue.typeIcon == Self.bugIcon)
        #expect(first.branch == "ACME-1/fix-the-login-page")
        let icon = try #require(Self.bugIcon)
        #expect(tasks.icon(at: icon) != nil)
        let calls = await finder.searchCalls
        #expect(calls.map(\.text) == ["login"])
        #expect(calls.first?.credentials == JiraCredentials(site: "acme.atlassian.net", email: "me@acme.com", token: "tok-1"))
    }

    // Catches: one request per keystroke, or the older text searched after the newer one
    @Test func textTypedWithinTheSettleTimeIsSearchedOnceForTheLatestText() async throws {
        let search = search(settle: .milliseconds(300))
        let older = Task { await search.search("lo") }
        try await Task.sleep(for: .milliseconds(30))
        let newer = await search.search("login")

        #expect(await older.value == nil)
        #expect(try newer?.get().count == 2)
        #expect(await finder.searchCalls.map(\.text) == ["login"])
    }

    // Catches: a slow reply for older text replacing the list of the newer text
    @Test func aReplyForAnOlderSearchIsDroppedEvenWhenItArrivesLast() async throws {
        let search = search()
        await finder.hold()
        let older = Task { await search.search("database") }
        await settle { await finder.searchCalls.count == 1 }
        let newer = Task { await search.search("login") }
        await settle { await finder.searchCalls.count == 2 }
        await finder.release()

        #expect(await older.value == nil)
        #expect(try await newer.value?.get().map(\.issue.key) == ["ACME-1", "ACME-2"])
    }

    // Catches: a search whose field moved on still reaching Jira
    @Test func aCancelledSearchSendsNothing() async {
        let pending = Task { await search(settle: .milliseconds(200)).search("login") }
        pending.cancel()

        #expect(await pending.value == nil)
        #expect(await finder.searchCalls.isEmpty)
    }

    // Catches: a token read, and so a Keychain prompt, while the user is in another app
    @Test func aSearchWaitsUntilTheAppIsActive() async throws {
        activity.isActive = false
        let pending = Task { await search().search("login") }
        try await Task.sleep(for: .milliseconds(60))
        #expect(await finder.searchCalls.isEmpty)
        #expect(secrets.reads == 0)

        activity.activate()

        #expect(try await pending.value?.get().count == 2)
    }

    // Catches: a search sent with half the credentials, or a missing setup reported without the way to fix it
    @Test(arguments: [account(site: nil), account(email: "new@acme.com")])
    func withoutCredentialsTheSearchSaysSoAndPointsToSettings(account: JiraAccount) async {
        tasks.configure(account)

        let result = await search().search("login")

        guard case let .failure(error)? = result else {
            Issue.record("expected a failure, got \(String(describing: result))")
            return
        }
        #expect(error.settings == "jira")
        #expect(error.description.contains("Settings > Jira"))
        #expect(await finder.searchCalls.isEmpty)
    }

    // Catches: a failure hidden as no matches, or a search that ignores the backoff and Retry-After of the refresh
    @Test(arguments: [JiraError.unreachable, .rateLimited(retryAfter: .seconds(30))])
    func aFailureSaysWhyAndHoldsTheNextSearchUntilTheWaitEnds(failure: JiraError) async {
        await finder.fail(with: failure)
        let first = await search().search("login")
        await finder.fail(with: nil)
        let second = await search().search("login")

        #expect(first == .failure(IssueError(failure.description, retryAfter: failure.retryAfter)))
        #expect(second == first)
        #expect(await finder.searchCalls.count == 1)
        #expect(tasks.problem == failure.description)
    }
}

@MainActor
private final class Activity {
    var isActive = true
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func next() async {
        await withCheckedContinuation { waiting.append($0) }
    }

    func activate() {
        isActive = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

private extension JiraError {
    var retryAfter: Duration? {
        if case let .rateLimited(wait) = self { wait } else { nil }
    }
}
