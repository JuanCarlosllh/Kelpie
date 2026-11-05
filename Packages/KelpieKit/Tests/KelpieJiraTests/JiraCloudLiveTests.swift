import AppKit
import Foundation
import KelpieCore
@testable import KelpieJira
import Testing

private let environment = ProcessInfo.processInfo.environment
private let isLive = environment["KELPIE_LIVE_JIRA"] == "1"
    && ["KELPIE_JIRA_SITE", "KELPIE_JIRA_EMAIL", "KELPIE_JIRA_TOKEN"].allSatisfy { environment[$0]?.isEmpty == false }

struct JiraCloudLiveTests {
    private static func credentials() -> JiraCredentials {
        JiraCredentials(
            site: environment["KELPIE_JIRA_SITE"] ?? "",
            email: environment["KELPIE_JIRA_EMAIL"] ?? "",
            token: environment["KELPIE_JIRA_TOKEN"] ?? "",
        )
    }

    private static func realKey() throws -> JiraIssueKey {
        try #require(JiraIssueKey(environment["KELPIE_JIRA_KEY"] ?? ""))
    }

    @Test("a real site returns the known issue and omits unknown keys and false matches", .enabled(if: isLive))
    func readsKnownAndUnknownKeys() async throws {
        let real = try Self.realKey()
        let unknown = try #require(JiraIssueKey("ZZZZ-999999"))
        let falseMatch = try #require(JiraIssueKey("UTF-8"))
        let issues = try await JiraCloud().issues(for: [real, unknown, falseMatch], with: Self.credentials())
        #expect(issues[real]?.summary.isEmpty == false)
        #expect(issues[unknown] == nil)
        #expect(issues[falseMatch] == nil)
    }

    @Test("a real type icon loads as an image", .enabled(if: isLive))
    func loadsTheTypeIcon() async throws {
        let cloud = JiraCloud()
        let real = try Self.realKey()
        let issue = try #require(await cloud.issues(for: [real], with: Self.credentials())[real])
        let url = try #require(issue.typeIcon)
        let data = try await cloud.icon(at: url, with: Self.credentials())
        #expect(NSImage(data: data) != nil)
    }
}
