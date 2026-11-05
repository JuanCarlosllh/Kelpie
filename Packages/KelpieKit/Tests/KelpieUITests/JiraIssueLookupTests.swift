import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct JiraIssueLookupTests {
    nonisolated static let site = "acme.atlassian.net"
    nonisolated static let link = "https://acme.atlassian.net/browse/ACME-12"

    private let finder = RecordingJira()
    private let secrets = CountedSecrets()
    private let tasks: JiraTasks

    init() async {
        tasks = JiraTasks(finder: finder, secrets: secrets)
        secrets.keep("tok-1", for: "me@acme.com@\(Self.site)")
        let key = JiraIssueKey("ACME-12")!
        await finder.know([JiraIssue(key: key, summary: "Fix login", typeName: "Bug", typeIcon: nil, status: "To Do", category: .toDo)])
        tasks.configure(Self.account())
    }

    nonisolated static let incomplete = [account(site: nil), account(email: nil), account(email: "nobody@acme.com")]

    nonisolated static func account(site: String? = site, email: String? = "me@acme.com") -> JiraAccount {
        var stored: [SettingKey: SettingValue] = [:]
        if let site { stored["jira.site"] = .string(site) }
        if let email { stored["jira.email"] = .string(email) }
        return JiraAccount(values: SettingValues(stored: stored))
    }

    private func failure(of text: String) async -> CommandError? {
        do throws(CommandError) {
            _ = try await tasks.branchName(for: text)
            return nil
        } catch {
            return error
        }
    }

    // Catches: the key alone as the branch, or a folder that keeps the slash of the branch
    @Test(arguments: ["ACME-12", JiraIssueLookupTests.link, "<\(JiraIssueLookupTests.link)>"])
    func aFoundIssueNamesTheBranchAfterItsSummary(text: String) async throws {
        let found = try await tasks.branchName(for: text)

        #expect(found == JiraIssueBranch(branch: "ACME-12/fix-login", summary: "Fix login", note: nil))
        #expect(try WorktreeName(found.branch).folder == "acme-12-fix-login")
        #expect(tasks.issue(forBranch: found.branch)?.summary == "Fix login")
    }

    // Catches: a bare key that Jira cannot answer blocking the worktree instead of naming it
    @Test func aKeyJiraCannotResolveIsUsedAsTheName() async throws {
        #expect(try await tasks.branchName(for: "ACME-99")
            == JiraIssueBranch(branch: "ACME-99", summary: nil, note: "ACME-99 does not exist or you cannot see it"))
        await finder.fail(with: .unreachable)
        #expect(try await tasks.branchName(for: "ACME-12")
            == JiraIssueBranch(branch: "ACME-12", summary: nil, note: JiraError.unreachable.description))
    }

    // Catches: a bare key failing without credentials, which the smoke check relies on
    @Test(arguments: JiraIssueLookupTests.incomplete)
    func aKeyWithoutCredentialsIsUsedAsTheName(account: JiraAccount) async throws {
        tasks.configure(account)

        #expect(try await tasks.branchName(for: "ACME-12") == JiraIssueBranch(branch: "ACME-12", summary: nil, note: JiraTasks.notSetUp))
        #expect(await finder.issueCalls.isEmpty)
    }

    // Catches: a link that names an issue Kelpie could not check turned into a plain name
    @Test(arguments: JiraIssueLookupTests.incomplete)
    func aLinkWithoutCredentialsFails(account: JiraAccount) async {
        tasks.configure(account)

        #expect(await failure(of: Self.link) == .invalidArguments("add the site, email and token in Settings > Jira"))
        #expect(await finder.issueCalls.isEmpty)
    }

    // Catches: a link from another site sent to this site with its token
    @Test func aLinkOnAnotherSiteFailsNamingTheSite() async {
        #expect(await failure(of: "https://other.atlassian.net/browse/ACME-12") == .invalidArguments("the link is not on acme.atlassian.net"))
        #expect(await finder.issueCalls.isEmpty)
    }

    // Catches: a link Jira cannot resolve silently falling back to its key
    @Test func aLinkJiraCannotResolveFailsWithTheReason() async {
        #expect(await failure(of: "https://acme.atlassian.net/browse/ACME-99") == .invalidArguments("ACME-99 does not exist or you cannot see it"))
        await finder.fail(with: .notAuthenticated)
        #expect(await failure(of: Self.link) == .invalidArguments(JiraError.notAuthenticated.description))
    }

    // Catches: a plain name sent to Jira as if it were an issue
    @Test func aNameIsNotAnIssue() async {
        #expect(await failure(of: "fix login") == .invalidArguments("give a Jira issue link or key"))
    }

    // Catches: text from a Jira summary reaching git as an option, a path step or a character git refuses
    @Test(arguments: [
        "../../etc/passwd", "-oProxyCommand=touch x", "a..b", "x.lock", "@{u}", "日本語", "feat: ~^[\\ ?*", String(repeating: "a", count: 400), "  ",
        "\u{202E}evil",
    ])
    func aHostileSummaryStillGivesASafeBranch(summary: String) async throws {
        let key = try #require(JiraIssueKey("ACME-12"))
        await finder.know([JiraIssue(key: key, summary: summary, typeName: "Bug", typeIcon: nil, status: "To Do", category: .toDo)])

        let found = try await tasks.branchName(for: "ACME-12")
        let name = try WorktreeName(found.branch)

        #expect(found.branch.wholeMatch(of: /ACME-12(\/[a-z0-9]+(-[a-z0-9]+)*)?/) != nil)
        #expect(name.folder.wholeMatch(of: /[a-z0-9]+(-[a-z0-9]+)*/) != nil)
    }
}
