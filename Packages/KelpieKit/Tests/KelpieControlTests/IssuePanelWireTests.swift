import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct IssuePanelWireTests {
    /// Smoke reads the reason the section gives for a space without an issue.
    @Test func aWindowReportsWhyTheIssueSectionIsEmpty() throws {
        let panel = IssuePanelSnapshot(space: "scratchpad", absence: "scratchpad", message: "The Scratchpad has no issue.")
        let line = try LineCodec.encode(AppSnapshot(
            version: "1",
            windows: [WindowSnapshot(number: 1, title: "", isKey: true, frame: .zero, issuePanel: panel)],
        ))
        #expect(String(bytes: line, encoding: .utf8)?.contains(
            #""issuePanel":{"absence":"scratchpad","isLoading":false,"message":"The Scratchpad has no issue.","space":"scratchpad"}"#,
        ) == true)
    }

    /// Scripts and agents read the issue's people, hierarchy and comments here.
    @Test func aLoadedPanelReportsTheIssue() throws {
        let status = IssueStatus(name: "In Progress", category: .inProgress)
        var details = IssueDetails(summary: IssueSummary(key: "ACME-1", title: "Fix", status: status, typeName: "Bug", typeIcon: nil, url: nil))
        details.team = "Platform"
        details.parent = IssueSummary(key: "ACME-0", title: "Epic", status: status, typeName: nil, typeIcon: nil, url: nil)
        details.comments = [IssueComment(
            id: "9001",
            author: IssuePerson(name: "Ana", avatarURL: nil),
            body: "Done",
            created: Date(timeIntervalSince1970: 0),
            updated: nil,
            url: nil,
        )]
        let panel = IssuePanelSnapshot(space: "/w/app/x", tracker: "jira", key: "ACME-1", issue: details)
        let line = try LineCodec.encode(AppSnapshot(
            version: "1",
            windows: [WindowSnapshot(number: 1, title: "", isKey: true, frame: .zero, issuePanel: panel)],
        ))
        let text = try #require(String(bytes: line, encoding: .utf8))
        #expect(text.contains(#""team":"Platform""#) && text.contains(#""tracker":"jira""#))
        #expect(text.contains(#""parent":{"key":"ACME-0""#) && text.contains(#""body":"Done""#))
    }
}
