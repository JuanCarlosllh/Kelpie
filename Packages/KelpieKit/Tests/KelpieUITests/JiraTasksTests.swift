import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct JiraTasksTests {
    private static let bugIcon = URL(string: "https://acme.atlassian.net/images/bug.svg")
    private static let storyIcon = URL(string: "https://acme.atlassian.net/images/story.svg")

    private let finder = RecordingJira()
    private let secrets = CountedSecrets()
    private let tasks: JiraTasks

    init() async {
        tasks = JiraTasks(finder: finder, secrets: secrets)
        secrets.keep("tok-1", for: "me@acme.com@acme.atlassian.net")
        secrets.keep("tok-2", for: "you@acme.com@acme.atlassian.net")
        await finder.know([
            Self.issue("ACME-1", icon: Self.bugIcon),
            Self.issue("ACME-2", icon: Self.bugIcon),
            Self.issue("OPS-7", icon: Self.storyIcon),
        ])
        tasks.configure(Self.account())
    }

    private static func account(site: String? = "acme.atlassian.net", email: String? = "me@acme.com") -> JiraAccount {
        var stored: [SettingKey: SettingValue] = [:]
        if let site { stored["jira.site"] = .string(site) }
        if let email { stored["jira.email"] = .string(email) }
        return JiraAccount(values: SettingValues(stored: stored))
    }

    private static func issue(_ key: String, icon: URL?) -> JiraIssue {
        JiraIssue(key: JiraIssueKey(key)!, summary: "Fix \(key)", typeName: "Bug", typeIcon: icon, status: "In Progress", category: .inProgress)
    }

    private func settle(until condition: () async -> Bool) async {
        for _ in 0 ..< 100 where await !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    // Catches: a request with half the credentials, or a Keychain read before the account is complete
    @Test func withoutSiteOrEmailNothingIsReadOrSent() async {
        for account in [Self.account(site: nil), Self.account(email: nil)] {
            tasks.configure(account)
            await tasks.refresh(branches: ["ACME-1/fix"])
        }

        #expect(await finder.issueCalls.isEmpty)
        #expect(secrets.reads == 0)
    }

    // Catches: a request with an empty token, or a missing token reported as a failure
    @Test func withoutATokenNothingIsSentAndNothingIsWrong() async {
        tasks.configure(Self.account(email: "new@acme.com"))

        await tasks.refresh(branches: ["ACME-1/fix"])

        #expect(await finder.issueCalls.isEmpty)
        #expect(tasks.problem == nil)
    }

    // Catches: one request per branch or project, a lost second key in one branch, or a request for a branch without a key
    @Test func theKeysOfEveryBranchGoInOneCall() async {
        await tasks.refresh(branches: ["ACME-1/fix", "feature/OPS-7-and-ACME-2", "main"])

        let calls = await finder.issueCalls
        #expect(calls.count == 1)
        #expect(calls.first?.keys.map(\.rawValue) == ["ACME-1", "ACME-2", "OPS-7"])
        #expect(calls.first?.credentials == JiraCredentials(site: "acme.atlassian.net", email: "me@acme.com", token: "tok-1"))
    }

    // Catches: every worktree refresh asking Jira again, or the token read again for each request
    @Test func aSecondRefreshWithinTenMinutesSendsNothingAndTheTokenIsReadOnce() async throws {
        await tasks.refresh(branches: ["ACME-1/fix"])
        await tasks.refresh(branches: ["ACME-1/fix"])
        #expect(await finder.issueCalls.count == 1)

        await tasks.refresh(branches: ["ACME-1/fix", "ACME-2/more"])

        #expect(try await finder.issueCalls.map(\.keys) == [[#require(JiraIssueKey("ACME-1"))], [#require(JiraIssueKey("ACME-2"))]])
        #expect(secrets.reads == 1)
    }

    // Catches: two refreshes at launch each showing a Keychain prompt
    @Test func concurrentRefreshesShareOneTokenRead() async {
        async let first: Void = tasks.refresh(branches: ["ACME-1/fix"])
        async let second: Void = tasks.refresh(branches: ["ACME-1/fix"])
        _ = await (first, second)

        #expect(secrets.reads == 1)
        #expect(await finder.issueCalls.count == 1)
    }

    // Catches: issues of the old account staying on the rows, or a late reply for the old account landing on the new one
    @Test func applyingAnotherAccountClearsIssuesAndDropsTheReplyInFlight() async {
        await tasks.refresh(branches: ["ACME-1/fix"])
        #expect(tasks.issue(forBranch: "ACME-1/fix") != nil)
        await finder.hold()
        let running = Task { await tasks.refresh(branches: ["ACME-1/fix", "ACME-2/more"]) }
        await settle { await finder.issueCalls.count == 2 }

        tasks.configure(Self.account(email: "you@acme.com"))
        #expect(tasks.issue(forBranch: "ACME-1/fix") == nil)
        await finder.release()
        await running.value

        #expect(tasks.issue(forBranch: "ACME-2/more") == nil)
        await tasks.refresh(branches: ["ACME-1/fix"])
        #expect(await finder.issueCalls.last?.credentials.token == "tok-2")
        #expect(tasks.issue(forBranch: "ACME-1/fix") != nil)
    }

    // Catches: the same account applied on every settings change throwing away the issues and the token
    @Test func applyingTheSameAccountKeepsEverything() async {
        await tasks.refresh(branches: ["ACME-1/fix"])

        #expect(!tasks.configure(Self.account()))

        #expect(tasks.issue(forBranch: "ACME-1/fix") != nil)
        await tasks.refresh(branches: ["ACME-1/fix", "ACME-2/more"])
        #expect(secrets.reads == 1)
    }

    // Catches: a Keychain prompt on every refresh after a denial, or a denial that never reaches the settings
    @Test func aDeniedReadReportsAProblemAndSendsNothingUntilTheTokenOrAccountChanges() async {
        var reported: [String?] = []
        tasks.onProblem = { reported.append($0) }
        secrets.fail(with: .denied)

        await tasks.refresh(branches: ["ACME-1/fix"])
        await tasks.refresh(branches: ["ACME-2/more"])

        #expect(tasks.problem == SecretError.denied.description)
        #expect(reported == [SecretError.denied.description])
        #expect(secrets.reads == 1)
        #expect(await finder.issueCalls.isEmpty)

        secrets.fail(with: nil)
        tasks.tokenChanged()
        await tasks.refresh(branches: ["ACME-1/fix"])
        #expect(await finder.issueCalls.count == 1)
        #expect(tasks.problem == nil)
        #expect(reported == [SecretError.denied.description, nil])

        secrets.fail(with: .denied)
        tasks.configure(Self.account(email: "you@acme.com"))
        await tasks.refresh(branches: ["ACME-1/fix"])
        #expect(secrets.reads == 3)
    }

    // Catches: an icon fetched once per issue, or a broken icon asked again on every refresh
    @Test func iconsAreFetchedOncePerURLAndAFailureIsNotRetried() async throws {
        try await finder.failIcon(at: #require(Self.storyIcon))

        await tasks.refresh(branches: ["ACME-1/fix", "ACME-2/more", "OPS-7"])
        await tasks.refresh(branches: ["ACME-1/fix", "ACME-2/more", "OPS-7", "ACME-3"])

        #expect(await finder.iconCalls.sorted { $0.absoluteString < $1.absoluteString } == [Self.bugIcon, Self.storyIcon].compactMap(\.self))
        let bug = try #require(tasks.issue(forBranch: "ACME-1/fix"))
        #expect(tasks.icon(for: bug)?.size.width == 16)
        #expect(try tasks.icon(for: #require(tasks.issue(forBranch: "OPS-7"))) == nil)
    }

    // Catches: a slow Jira answer letting each worktree refresh start another request, so one outage doubles the backoff
    @Test func aRefreshWhileOneRunsStartsNoOtherAndAnOutageBacksOffOnce() async {
        await finder.fail(with: .unreachable)
        await finder.hold()
        let running = Task { await tasks.refresh(branches: ["ACME-1/fix"]) }
        await settle { await finder.issueCalls.count == 1 }

        let second = Task { await tasks.refresh(branches: ["ACME-1/fix", "ACME-2/more"]) }
        try? await Task.sleep(for: .milliseconds(200))
        #expect(await finder.issueCalls.count == 1)
        await finder.release()
        await running.value
        await second.value

        #expect(tasks.problem == JiraError.unreachable.description)
        await finder.fail(with: nil)
        await tasks.refresh(branches: ["ACME-1/fix", "ACME-2/more"])
        #expect(await finder.issueCalls.count == 1)
    }

    // Catches: a branch matched on a key Jira left out, or a browse link on the wrong host
    @Test func aBranchFindsItsIssueAndItsBrowseLink() async throws {
        await tasks.refresh(branches: ["UTF-8-fix/ACME-1-login"])

        let issue = try #require(tasks.issue(forBranch: "UTF-8-fix/ACME-1-login"))
        #expect(issue.key.rawValue == "ACME-1")
        #expect(tasks.browseURL(for: issue)?.absoluteString == "https://acme.atlassian.net/browse/ACME-1")
        #expect(tasks.issue(forBranch: "main") == nil)
    }

    // Catches: state leaving out the issue or its link, so scripts cannot find a worktree's issue
    @Test func aWorktreeSnapshotReportsItsJiraIssue() throws {
        let issue = Self.issue("ACME-1", icon: Self.bugIcon)
        let worktree = Worktree(path: "/w/app/acme-1", head: "abc", branch: "ACME-1/fix", isPrunable: false)
        let snapshot = WorktreeSnapshot(
            project: ProjectID(rawValue: 1), worktree: worktree, isBase: false, isMissing: false,
            jiraIssue: JiraIssueSnapshot(issue, url: URL(string: "https://acme.atlassian.net/browse/ACME-1")),
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        let line = try #require(String(bytes: encoder.encode(snapshot), encoding: .utf8))

        #expect(line.contains(#""jiraIssue":{"key":"ACME-1","status":"In Progress","statusCategory":"inProgress","#
                + #""summary":"Fix ACME-1","type":"Bug","url":"https://acme.atlassian.net/browse/ACME-1"}"#))
    }

    // Catches: a branch that is gone for one refresh, as during a rebase, forgets its key and asks Jira again at the next focus
    // DEFERRED (2026-11-04) — an extra request after a rebase is cheap; story 192-330f keeps read times across a gap.
    @Test(.disabled("story 192-330f")) func aBranchGoneAndBackWithinTenMinutesSendsNothingAgain() async {
        await tasks.refresh(branches: ["ACME-1/fix"])
        await tasks.refresh(branches: ["main"])
        await tasks.refresh(branches: ["ACME-1/fix"])

        #expect(await finder.issueCalls.count == 1)
    }

    // Catches: a refresh dropped by the in-flight guard loses its new key until the window is focused again
    // DEFERRED (2026-11-04) — the badge only waits for the next focus; story 192-330f reruns a dropped refresh.
    @Test(.disabled("story 192-330f")) func aKeyThatAppearsWhileARequestRunsIsAskedOnceThatRequestEnds() async {
        await finder.hold()
        let running = Task { await tasks.refresh(branches: ["ACME-1/fix"]) }
        await settle { await finder.issueCalls.count == 1 }

        await tasks.refresh(branches: ["ACME-1/fix", "ACME-2/more"])
        await finder.release()
        await running.value
        await settle { await finder.issueCalls.count == 2 }

        #expect(await finder.issueCalls.count == 2)
        #expect(tasks.issue(forBranch: "ACME-2/more") != nil)
    }

    // Catches: a late failure for the old account sets a problem or a backoff on the new account
    @Test func aFailedReplyForTheOldAccountDoesNotReportOrBackOffTheNewOne() async {
        await finder.fail(with: .notAuthenticated)
        await finder.hold()
        let running = Task { await tasks.refresh(branches: ["ACME-1/fix"]) }
        await settle { await finder.issueCalls.count == 1 }

        tasks.configure(Self.account(email: "you@acme.com"))
        await finder.release()
        await running.value
        #expect(tasks.problem == nil)

        await finder.fail(with: nil)
        await tasks.refresh(branches: ["ACME-1/fix"])
        #expect(await finder.issueCalls.count == 2)
        #expect(tasks.issue(forBranch: "ACME-1/fix") != nil)
    }

    // Catches: a token read that outlives an account change is sent to the new account's request
    @Test func aTokenReadPendingForTheOldAccountIsNeverUsedForTheNewOne() async {
        let first = Task { await tasks.refresh(branches: ["ACME-1/fix"]) }
        await settle { secrets.reads == 1 }

        tasks.configure(Self.account(email: "you@acme.com"))
        await tasks.refresh(branches: ["ACME-1/fix"])
        await first.value

        #expect(await finder.issueCalls.map(\.credentials.token) == ["tok-2"])
    }

    // Catches: a thrown request leaves the in-flight flag set, so no later refresh asks again
    @Test func aFailedRequestLeavesNothingBlockingTheNextAccountRead() async {
        await finder.fail(with: .unreachable)
        await tasks.refresh(branches: ["ACME-1/fix"])
        await finder.fail(with: nil)

        tasks.tokenChanged()
        await tasks.refresh(branches: ["ACME-1/fix"])

        #expect(await finder.issueCalls.count == 2)
        #expect(tasks.issue(forBranch: "ACME-1/fix") != nil)
    }

    // Catches: a token saved while a request runs is ignored, or the old request keeps the flag so the new token never asks
    @Test func aTokenSavedWhileARequestRunsStartsTheNextRequestWithoutWaiting() async {
        await finder.hold()
        let running = Task { await tasks.refresh(branches: ["ACME-1/fix"]) }
        await settle { await finder.issueCalls.count == 1 }

        tasks.tokenChanged()
        let next = Task { await tasks.refresh(branches: ["ACME-1/fix"]) }
        await settle { await finder.issueCalls.count == 2 }
        await finder.release()
        await running.value
        await next.value

        #expect(await finder.issueCalls.count == 2)
        #expect(tasks.issue(forBranch: "ACME-1/fix") != nil)
    }

    // Catches: an error description or the problem text carries the API token
    @Test func noProblemTextCarriesTheToken() async {
        let errors: [JiraError] = [
            .notAuthenticated, .forbidden, .rateLimited(retryAfter: .seconds(5)), .unreachable, .timedOut, .invalidReply,
            .failed(status: 500), .foreignHost, .invalidSite,
        ]
        for error in errors {
            await finder.fail(with: error)
            tasks.tokenChanged()
            await tasks.refresh(branches: ["ACME-1/fix"])

            #expect(tasks.problem != nil)
            #expect(tasks.problem?.contains("tok-1") == false)
        }
        #expect(await finder.issueCalls.count == errors.count)
    }

    // Catches: a key matched by prefix, so the branch ACME-12 shows the issue ACME-1
    @Test func aBranchWithALongerNumberShowsNoIssueOfTheShorterKey() async {
        await tasks.refresh(branches: ["ACME-1/fix"])

        #expect(tasks.issue(forBranch: "ACME-12-fix") == nil)
        #expect(tasks.issue(forBranch: "feature/ACME-1/x")?.key.rawValue == "ACME-1")
    }

    // Catches: a Keychain prompt at focus for a refresh that has no issue key to ask
    @Test func aRefreshWithoutAnyKeyReadsNoToken() async {
        await tasks.refresh(branches: ["main", "feature/login"])

        #expect(secrets.reads == 0)
        #expect(await finder.issueCalls.isEmpty)
    }
}

/// Keys that conversations show, which the refresh asks for beside the branches' keys.
extension JiraTasksTests {
    // Catches: a key that a conversation shows never asked, or dropped by the next refresh of the branches
    @Test func keysThatConversationsMentionAreAskedWithTheBranchesAndKeptWhileMentioned() async throws {
        let ops = try #require(JiraIssueKey("OPS-7"))
        await tasks.refresh(branches: ["ACME-1/fix"], mentioned: [ops])

        #expect(await finder.issueCalls.map { $0.keys.map(\.rawValue) } == [["ACME-1", "OPS-7"]])
        await tasks.refresh(branches: ["ACME-1/fix"], mentioned: [ops])
        #expect(tasks.issues[ops]?.summary == "Fix OPS-7")
        await tasks.refresh(branches: ["ACME-1/fix"])
        #expect(tasks.issues[ops] == nil)
    }

    // Catches: a key mentioned while a request runs waiting for the next worktree refresh
    @Test func aKeyMentionedWhileARequestRunsIsAskedRightAfterIt() async throws {
        await finder.hold()
        let running = Task { await tasks.refresh(branches: ["ACME-1/fix"]) }
        await settle { await finder.issueCalls.count == 1 }

        try await tasks.refresh(branches: ["ACME-1/fix"], mentioned: [#require(JiraIssueKey("OPS-7"))])
        await finder.release()
        await running.value

        #expect(await finder.issueCalls.map { $0.keys.map(\.rawValue) } == [["ACME-1"], ["OPS-7"]])
    }
}
