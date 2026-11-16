import AppKit
import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct IssueTasksTests {
    private let finder = RecordingJira()
    private let secrets = CountedSecrets()
    private let jira: JiraTasks
    private let tasks: IssueTasks
    private let acme1 = IssueReference(tracker: "jira", key: "ACME-1")

    init() async throws {
        jira = JiraTasks(finder: finder, secrets: secrets)
        tasks = IssueTasks(trackers: [jira])
        secrets.keep("tok-1", for: "me@acme.com@acme.atlassian.net")
        try await finder.know([Self.issue("ACME-1"), Self.issue("ACME-2")])
        jira.configure(Self.account())
    }

    private static func account(email: String = "me@acme.com") -> JiraAccount {
        JiraAccount(values: SettingValues(stored: ["jira.site": .string("acme.atlassian.net"), "jira.email": .string(email)]))
    }

    private static func issue(_ key: String) throws -> JiraIssue {
        try JiraIssue(key: #require(JiraIssueKey(key)), summary: "Fix \(key)", typeName: "Bug", typeIcon: nil, status: "In Progress", category: .inProgress)
    }

    private func settle(until condition: () async -> Bool) async {
        for _ in 0 ..< 100 where await !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    // Catches: a branch with a known key reported as looking, or the sidebar's summary not reused
    @Test func aKnownKeyIsFoundWithItsSidebarSummary() async {
        #expect(tasks.branchIssue("feature/no-key") == BranchIssue.none)
        #expect(tasks.branchIssue("ACME-1/fix") == .looking)
        await jira.refresh(branches: ["ACME-1/fix", "ACME-99/gone"])
        guard case let .found("jira", summary) = tasks.branchIssue("ACME-1/fix") else { Issue.record("not found"); return }
        #expect(summary.title == "Fix ACME-1" && summary.url?.absoluteString == "https://acme.atlassian.net/browse/ACME-1")
        #expect(tasks.branchIssue("ACME-99/gone") == BranchIssue.none)
    }

    // Catches: a missing token left as "looking" forever instead of pointing at Settings
    @Test func aMissingTokenAsksForSettings() async {
        jira.configure(Self.account(email: "new@acme.com"))
        await jira.refresh(branches: ["ACME-1/fix"])
        #expect(tasks.branchIssue("ACME-1/fix") == .notConfigured(
            message: "Add the site, email and API token in Settings > Jira to see ACME-1.",
            settings: "jira",
        ))
    }

    // Catches: a request per sync while the user arrows through spaces, or the catalog read for every issue
    @Test func detailsAreAskedOnceForTheIssueTheUserStopsOn() async {
        tasks.schedule(IssueReference(tracker: "jira", key: "ACME-2"))
        tasks.schedule(acme1)
        tasks.schedule(acme1)
        await settle { tasks.details.details[acme1] != nil }
        #expect(await finder.detailCalls.map(\.key.rawValue) == ["ACME-1"])
        #expect(tasks.details.details[acme1]?.team == "Platform")
        tasks.schedule(nil)
        tasks.schedule(acme1)
        try? await Task.sleep(for: .milliseconds(500))
        #expect(await finder.detailCalls.count == 1)
        tasks.schedule(IssueReference(tracker: "jira", key: "ACME-2"))
        await settle { await finder.detailCalls.count == 2 }
        #expect(await finder.fieldCalls == 1)
    }

    // Catches: field IDs of one account reused for another site or token
    @Test func theFieldCatalogIsReadAgainAfterATokenChange() async throws {
        _ = try await jira.details(of: "ACME-1")
        jira.tokenChanged()
        _ = try await jira.details(of: "ACME-1")
        #expect(await finder.fieldCalls == 2)
    }

    // Catches: details of the old account drawn after the user switched accounts mid-request
    @Test func aReplyAfterAnAccountChangeIsDropped() async {
        await finder.hold()
        let read = Task { try await jira.details(of: "ACME-1") }
        await settle { await !finder.detailCalls.isEmpty }
        jira.configure(Self.account(email: "you@acme.com"))
        await finder.release()
        await #expect(throws: IssueError("the Jira account changed")) { try await read.value }
    }

    // Catches: a failure that clears the shown details, or a rate limit retried before Jira's wait
    @Test func aFailureKeepsTheReasonAndHonoursTheWait() async {
        await finder.failDetails(with: .rateLimited(retryAfter: .seconds(120)))
        tasks.schedule(acme1)
        await settle { tasks.details.errors[acme1] != nil }
        #expect(tasks.details.errors[acme1] == IssueError("Jira asked Kelpie to slow down", retryAfter: .seconds(120)))
        #expect(!tasks.details.isDue(acme1, now: .now + .seconds(90)))
    }
}

@MainActor
private final class ScriptedTracker: IssueTracking {
    let id = "fake"
    let name = "Fake"
    var asked: [String] = []
    var hold: Set<String> = []
    var results: [String: Result<IssueDetails, IssueError>] = [:]
    private var gates: [String: CheckedContinuation<Void, Never>] = [:]

    func branchIssue(_: String) -> BranchIssue { .none }
    func icon(at _: URL) -> NSImage? { nil }
    func search(_: String) async throws(IssueError) -> [IssueSuggestion] { [] }

    func release(_ key: String) {
        gates.removeValue(forKey: key)?.resume()
    }

    func details(of key: String) async throws(IssueError) -> IssueDetails {
        asked.append(key)
        if hold.contains(key) {
            await withCheckedContinuation { gates[key] = $0 }
        }
        let plain = IssueDetails(summary: IssueSummary(
            key: key, title: key, status: IssueStatus(name: "To Do", category: .toDo), typeName: nil, typeIcon: nil, url: nil,
        ))
        switch results[key] ?? .success(plain) {
        case let .success(details): return details
        case let .failure(error): throw error
        }
    }
}

@MainActor
private func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0 ..< 150 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}

@MainActor
struct IssueTasksSchedulingTests {
    private let tracker = ScriptedTracker()
    private let tasks: IssueTasks

    init() {
        tasks = IssueTasks(trackers: [tracker])
    }

    private func ref(_ key: String) -> IssueReference {
        IssueReference(tracker: "fake", key: key)
    }

    // Catches: each sync restarts the settle, so a section kept in sync every 100 ms never asks, or asks twice
    @Test func repeatedSchedulingOfOneIssueAsksOnce() async {
        for _ in 0 ..< 8 {
            tasks.schedule(ref("ACME-1"))
            try? await Task.sleep(for: .milliseconds(100))
        }
        #expect(await eventually { !tracker.asked.isEmpty })
        try? await Task.sleep(for: IssueTasks.settle * 2)
        #expect(tracker.asked == ["ACME-1"])
    }

    // Catches: hiding the section or leaving the app does not cancel the pending ask, so a Keychain prompt shows elsewhere
    @Test func schedulingNilDuringTheSettleCancelsTheAsk() async {
        tasks.schedule(ref("ACME-1"))
        try? await Task.sleep(for: .milliseconds(100))
        tasks.schedule(nil)
        try? await Task.sleep(for: IssueTasks.settle * 2)
        #expect(tracker.asked.isEmpty)
    }

    // Catches: a later schedule cancels the request on the wire, and its reply is lost
    @Test func aRequestOnTheWireSurvivesALaterSchedule() async {
        tracker.hold = ["ACME-1"]
        tasks.schedule(ref("ACME-1"))
        #expect(await eventually { tracker.asked == ["ACME-1"] })
        tasks.schedule(ref("ACME-2"))
        tasks.schedule(nil)
        tracker.release("ACME-1")
        #expect(await eventually { tasks.details.details[ref("ACME-1")] != nil })
    }

    // Catches: a failed ask is retried on the next sync, which hammers the tracker
    @Test func aFailedAskIsNotRetriedOnTheNextSync() async {
        tracker.results["ACME-1"] = .failure(IssueError("boom"))
        tasks.schedule(ref("ACME-1"))
        #expect(await eventually { tasks.details.errors[ref("ACME-1")] != nil })
        for _ in 0 ..< 4 {
            tasks.schedule(ref("ACME-1"))
            try? await Task.sleep(for: .milliseconds(150))
        }
        #expect(tracker.asked.count == 1)
    }
}

private struct FixedSecrets: SecretStoring {
    let token: String?
    func read(_: String) async throws(SecretError) -> String? { token }
    func contains(_: String) -> Bool { token != nil }
    func save(_: String, for _: String) throws(SecretError) {}
    func delete(_: String) throws(SecretError) {}
}

private final class CatalogJira: JiraIssueFinding, @unchecked Sendable {
    private let lock = NSLock()
    private var fieldCalls = 0
    private var failuresLeft: Int
    private var sprints: [String?] = []
    let delay: Duration
    let outcome: Result<[JiraIssueKey: JiraIssue], JiraError>

    init(failCatalogReads: Int = 0, delay: Duration = .zero, outcome: Result<[JiraIssueKey: JiraIssue], JiraError> = .success([:])) {
        failuresLeft = failCatalogReads
        self.delay = delay
        self.outcome = outcome
    }

    var catalogReads: Int { lock.withLock { fieldCalls } }
    var sprintsSeen: [String?] { lock.withLock { sprints } }

    func issues(for _: [JiraIssueKey], with _: JiraCredentials) async throws(JiraError) -> [JiraIssueKey: JiraIssue] {
        try outcome.get()
    }

    func icon(at _: URL, with _: JiraCredentials) async throws(JiraError) -> Data { Data() }
    func search(_: String, with _: JiraCredentials) async throws(JiraError) -> [JiraIssue] { [] }

    func fieldIDs(with _: JiraCredentials) async throws(JiraError) -> JiraFieldIDs {
        let fails = lock.withLock { () -> Bool in
            fieldCalls += 1
            defer { failuresLeft = max(0, failuresLeft - 1) }
            return failuresLeft > 0
        }
        try? await Task.sleep(for: delay)
        if fails { throw .unreachable }
        return JiraFieldIDs(team: "customfield_10001", sprint: "customfield_10020")
    }

    func details(of key: JiraIssueKey, fields: JiraFieldIDs, with _: JiraCredentials) async throws(JiraError) -> IssueDetails {
        lock.withLock { sprints.append(fields.sprint) }
        return IssueDetails(summary: IssueSummary(
            key: key.rawValue, title: key.rawValue, status: IssueStatus(name: "To Do", category: .toDo), typeName: nil, typeIcon: nil, url: nil,
        ))
    }
}

@MainActor
struct JiraTrackerEdgeTests {
    private let key1 = JiraIssueKey("ACME-1")!
    private let key2 = JiraIssueKey("ACME-2")!

    private func tasks(_ finder: CatalogJira, token: String? = "secret") throws -> JiraTasks {
        let tasks = JiraTasks(finder: finder, secrets: FixedSecrets(token: token))
        let values = try SettingValues().setting("jira.site", to: "acme.atlassian.net").setting("jira.email", to: "me@acme.com")
        tasks.configure(JiraAccount(values: values))
        return tasks
    }

    // Catches: two issues asked together each read the field catalog, so it is read twice per account and token
    @Test func theCatalogIsReadOnceWhenTwoIssuesAskTogether() async throws {
        let finder = CatalogJira(delay: .milliseconds(200))
        let jira = try tasks(finder)
        async let first = jira.readDetails(of: key1)
        async let second = jira.readDetails(of: key2)
        _ = try? await first
        _ = try? await second
        #expect(finder.catalogReads == 1)
    }

    // Catches: one failed catalog read hides Team and Sprint until the account changes
    @Test func aFailedCatalogReadIsTriedAgainOnTheNextIssue() async throws {
        let finder = CatalogJira(failCatalogReads: 1)
        let jira = try tasks(finder)
        _ = try await jira.readDetails(of: key1)
        _ = try await jira.readDetails(of: key2)
        #expect(finder.sprintsSeen.last == "customfield_10020")
    }

    // Catches: a missing token reads as looking forever, or stays notConfigured after the user adds one
    @Test func aMissingTokenReadsAsNotConfiguredUntilTheTokenChanges() async throws {
        let jira = try tasks(CatalogJira(), token: nil)
        #expect(jira.branchIssue("ACME-12/fix") == .looking)
        _ = await jira.credentials()
        guard case .notConfigured = jira.branchIssue("ACME-12/fix") else { Issue.record("not notConfigured"); return }
        #expect(jira.branchIssue("main") == BranchIssue.none)
        jira.tokenChanged()
        #expect(jira.branchIssue("ACME-12/fix") == .looking)
    }

    // Catches: details asked without any account, with an error that does not point at Settings
    @Test func detailsWithoutAnAccountFailAndPointAtSettings() async {
        let jira = JiraTasks(finder: CatalogJira(), secrets: FixedSecrets(token: "secret"))
        guard case .notConfigured = jira.branchIssue("ACME-12/fix") else { Issue.record("not notConfigured"); return }
        await #expect(throws: IssueError.self) { try await jira.readDetails(of: key1) }
    }

    // Catches: a failed bulk read reads as "no issue" and tells the user the branch names none
    @Test func aFailedReadIsUnavailableNotNoIssue() async throws {
        let jira = try tasks(CatalogJira(outcome: .failure(.unreachable)))
        await jira.refresh(branches: ["ACME-12/fix"])
        guard case .unavailable = jira.branchIssue("ACME-12/fix") else { Issue.record("not unavailable"); return }
    }
}
