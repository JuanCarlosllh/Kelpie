import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct JiraBrowseURLTests {
    private let tasks = JiraTasks(finder: RecordingJira(), secrets: CountedSecrets())

    private func account(site: String) -> JiraAccount {
        JiraAccount(values: SettingValues(stored: ["jira.site": .string(site), "jira.email": .string("me@acme.com")]))
    }

    private let issue = JiraIssue(key: JiraIssueKey("ACME-1")!, summary: "Fix", typeName: "Bug", typeIcon: nil, status: "Open", category: .toDo)

    // Catches: a hand-edited site with a path, userinfo, port or newline becoming the authority of the opened Jira link
    @Test func aHostileSiteNeverBuildsALink() throws {
        let sites = [
            "evil.example/x?", "acme.atlassian.net@evil.example", "evil.example:8080", "https://acme.atlassian.net",
            "acme.atlassian.net\n", " acme.atlassian.net", "acme..atlassian.net", "-acme.atlassian.net", "acme.atlassian.net/", "",
        ]
        for site in sites {
            tasks.configure(account(site: site))

            #expect(tasks.browseURL(for: issue) == nil, "site \(site.debugDescription)")
        }
        tasks.configure(account(site: "ACME.atlassian.net"))
        let url = try #require(tasks.browseURL(for: issue))
        #expect(url.scheme == "https")
        #expect(url.host(percentEncoded: false)?.lowercased() == "acme.atlassian.net")
        #expect(url.path == "/browse/ACME-1")
    }
}
