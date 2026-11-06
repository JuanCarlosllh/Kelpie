import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

struct IssueLinkTests {
    private static let status = IssueStatus(name: "To Do", category: .toDo)

    private static func summary(_ key: String) -> IssueSummary {
        IssueSummary(key: key, title: key, status: status, typeName: nil, typeIcon: nil, url: URL(string: "https://acme.atlassian.net/browse/\(key)"))
    }

    private static let panel: IssuePanel = {
        var details = IssueDetails(summary: summary("ACME-1"))
        details.parent = summary("ACME-0")
        details.subtasks = [summary("ACME-2")]
        details.links = [IssueRelation(relation: "blocks", issue: summary("ACME-3"))]
        details.description = "See [the spec](https://docs.example/spec) and [notes](/wiki/x)."
        details.comments = [IssueComment(
            id: "9001", author: IssuePerson(name: "Ana", avatarURL: nil), body: "Logs at <https://logs.example/1>",
            created: .now, updated: nil, url: URL(string: "https://acme.atlassian.net/browse/ACME-1?focusedCommentId=9001"),
        )]
        return .shown(tracker: "jira", summary("ACME-1"), details: details, problem: nil)
    }()

    private func url(_ item: IssueItem, panel: IssuePanel = panel) throws -> String {
        try IssueLink.url(item: item, panel: panel).absoluteString
    }

    // Catches: the title click opening nothing, or a related issue opened by a key the section never showed
    @Test func issuesOpenOnlyWhenTheSectionShowsThem() throws {
        #expect(try url(.page) == "https://acme.atlassian.net/browse/ACME-1")
        #expect(try url(.issue("ACME-0")) == "https://acme.atlassian.net/browse/ACME-0")
        #expect(try url(.issue("ACME-2")) == "https://acme.atlassian.net/browse/ACME-2")
        #expect(try url(.issue("ACME-3")) == "https://acme.atlassian.net/browse/ACME-3")
        #expect(throws: CommandError.invalidArguments("the section shows no issue ACME-9")) { try url(.issue("ACME-9")) }
    }

    // Catches: the socket opening any URL it is handed, or a relative link left unresolved
    @Test func linksOpenOnlyWhenTheShownTextHoldsThem() throws {
        #expect(try url(.link("https://docs.example/spec")) == "https://docs.example/spec")
        #expect(try url(.link("https://acme.atlassian.net/wiki/x")) == "https://acme.atlassian.net/wiki/x")
        #expect(throws: CommandError.invalidArguments("the description has no such link")) { try url(.link("https://evil.example")) }
        #expect(try url(.comment("9001", link: nil)) == "https://acme.atlassian.net/browse/ACME-1?focusedCommentId=9001")
        #expect(try url(.comment("9001", link: "https://logs.example/1")) == "https://logs.example/1")
        #expect(throws: CommandError.invalidArguments("this comment has no such link")) { try url(.comment("9001", link: "https://docs.example/spec")) }
        #expect(throws: CommandError.invalidArguments("no such comment on this issue")) { try url(.comment("1", link: nil)) }
    }

    @Test func spacesWithoutAnIssueFail() {
        #expect(throws: CommandError.invalidArguments("the Scratchpad has no issue")) { try url(.page, panel: .absent(.scratchpad)) }
        #expect(throws: CommandError.invalidArguments("this space has no issue")) { try url(.page, panel: .absent(.noIssue)) }
    }

    // Catches: issue and comment both accepted, so one silently wins
    @Test func argumentsNameOneItem() throws {
        #expect(try IssueItem.target(in: [:]).item == .page)
        #expect(try IssueItem.target(in: ["issue": "ACME-2"]).item == .issue("ACME-2"))
        #expect(try IssueItem.target(in: ["comment": "1", "link": "https://x.example"]).item == .comment("1", link: "https://x.example"))
        #expect(try IssueItem.target(in: ["link": "https://x.example"]).item == .link("https://x.example"))
        #expect(try IssueItem.target(in: ["space": "scratchpad"]).space == .scratchpad)
        #expect(throws: CommandError.invalidArguments("pass issue without comment or link")) { try IssueItem.target(in: ["issue": "A-1", "link": "x"]) }
        #expect(throws: CommandError.invalidArguments("issue, comment and link need a value")) { try IssueItem.target(in: ["comment": ""]) }
        #expect(throws: (any Error).self) { try IssueItem.target(in: ["bogus": "1"]) }
    }
}

struct IssueLinkSafetyTests {
    private static let page = "https://acme.atlassian.net/browse/ACME-1"

    private static func summary(_ key: String, url: String? = nil) -> IssueSummary {
        IssueSummary(
            key: key, title: key, status: IssueStatus(name: "To Do", category: .toDo),
            typeName: nil, typeIcon: nil, url: url.flatMap { URL(string: $0) },
        )
    }

    private static func shown(_ edit: (inout IssueDetails) -> Void = { _ in }) -> IssuePanel {
        var details = IssueDetails(summary: summary("ACME-1", url: page))
        edit(&details)
        return .shown(tracker: "jira", details.summary, details: details, problem: nil)
    }

    // Catches: link= opens any scheme a socket client names, or a link inside a code block, instead of web links the text shows
    @Test func linkOpensOnlyWebLinksTheDescriptionShows() throws {
        let panel = Self.shown {
            $0.description = "[web](https://docs.example.com/a) [file](file:///etc/hosts) [js](javascript:alert(1))"
                + " [smb](smb://nas/share)\n\n```\nhttps://in-code.example.com/\n```"
        }
        #expect(try IssueLink.url(item: .link("https://docs.example.com/a"), panel: panel) == URL(string: "https://docs.example.com/a"))
        for refused in ["file:///etc/hosts", "javascript:alert(1)", "smb://nas/share", "https://in-code.example.com/"] {
            #expect(throws: CommandError.self) { try IssueLink.url(item: .link(refused), panel: panel) }
        }
    }

    // Catches: issue= matches loosely (case, spaces, path tricks) or opens a related issue that has no page
    @Test func issueKeyMatchesExactlyAndNeedsAPage() throws {
        let panel = Self.shown {
            $0.subtasks = [Self.summary("ACME-2", url: "https://acme.atlassian.net/browse/ACME-2")]
            $0.links = [IssueRelation(relation: "relates to", issue: Self.summary("NOPAGE-1"))]
        }
        #expect(try IssueLink.url(item: .issue("ACME-2"), panel: panel) == URL(string: "https://acme.atlassian.net/browse/ACME-2"))
        for refused in ["acme-2", "ACME-2 ", "ACME-2/../x", "NOPAGE-1", ""] {
            #expect(throws: CommandError.self) { try IssueLink.url(item: .issue(refused), panel: panel) }
        }
    }

    // Catches: before the details arrive, issue= or a comment opens something taken from the sidebar summary
    @Test func relatedItemsFailBeforeTheDetailsArrive() {
        let panel = IssuePanel.shown(tracker: "jira", Self.summary("ACME-1", url: Self.page), details: nil, problem: nil)
        #expect(throws: CommandError.self) { try IssueLink.url(item: .issue("ACME-1"), panel: panel) }
        #expect(throws: CommandError.self) { try IssueLink.url(item: .comment("1", link: nil), panel: panel) }
        #expect(throws: CommandError.self) { try IssueLink.url(item: .link("https://a.example/"), panel: panel) }
    }

    // Catches: a space without an issue opens a page for some item, or an issue without a URL opens an empty address
    @Test func everyItemFailsWithoutAnIssueOrAPage() {
        let absences: [IssueAbsence] = [.scratchpad, .noBranch, .noIssue, .looking, .unavailable("x"), .notConfigured(message: "m", settings: "jira")]
        let items: [IssueItem] = [.page, .issue("ACME-1"), .comment("1", link: nil), .link("https://a.example/")]
        for absence in absences {
            for item in items {
                #expect(throws: CommandError.self) { try IssueLink.url(item: item, panel: .absent(absence)) }
            }
        }
        let noPage = IssuePanel.shown(tracker: "jira", Self.summary("ACME-1"), details: nil, problem: nil)
        #expect(throws: CommandError.self) { try IssueLink.url(item: .page, panel: noPage) }
    }

    // Catches: a conflicting, empty or unknown argument reaches the opener instead of failing
    @Test(arguments: [
        ["issue": "ACME-1", "comment": "1"],
        ["link": ""],
        ["issue": ""],
        ["comment": "1", "link": ""],
        ["space": "scratchpad", "path": "/etc/hosts"],
        ["url": "https://evil.example"],
    ])
    func badArgumentsFail(arguments: [String: String]) {
        #expect(throws: CommandError.self) { try IssueItem.target(in: arguments) }
    }
}
