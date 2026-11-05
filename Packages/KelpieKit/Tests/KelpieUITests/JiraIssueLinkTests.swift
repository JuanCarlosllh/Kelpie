import AppKit
import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct JiraIssueLinkTests {
    private let app = ProjectID(rawValue: 1)
    private let feature = "/w/app/feature"
    private let site = "acme.atlassian.net"

    private func workspace(selecting space: Space? = nil) throws -> Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.update([
            Worktree(path: "/work/app", head: "abc1234", branch: "ACME-7-base", isPrunable: false),
            Worktree(path: feature, head: "abc1234", branch: "ACME-1/feature", isPrunable: false),
            Worktree(path: "/w/app/detached", head: "abc1234", branch: nil, isPrunable: false),
            Worktree(path: "/w/app/plain", head: "abc1234", branch: "spike", isPrunable: false),
        ], of: app)
        if let space { try workspace.select(space) }
        return workspace
    }

    private static func issue(_ key: String, summary: String = "Fix login") -> JiraIssue {
        JiraIssue(key: JiraIssueKey(key)!, summary: summary, typeName: "Bug", typeIcon: nil, status: "In Progress", category: .inProgress)
    }

    private func link(_ space: Space?, in workspace: Workspace, found: [String: JiraIssue], site: String? = "acme.atlassian.net") throws(CommandError) -> URL {
        try JiraIssueLink.url(
            of: space,
            in: workspace,
            issue: { found[$0.rawValue] },
            browseURL: { issue in site.flatMap { URL(string: "https://\($0)/browse/\(issue.key.rawValue)") } },
        )
    }

    private func error(_ body: () throws(CommandError) -> URL) -> CommandError? {
        do { _ = try body() } catch { return error }
        return nil
    }

    // catches: the link ignoring the space and opening the base branch's issue for every row
    @Test func aWorktreeOpensTheIssueOfItsBranch() throws {
        let url = try link(.worktree(feature), in: workspace(), found: ["ACME-1": Self.issue("ACME-1"), "ACME-7": Self.issue("ACME-7")])

        #expect(url.absoluteString == "https://acme.atlassian.net/browse/ACME-1")
    }

    // catches: a project space failing because only worktree spaces were resolved
    @Test func aProjectOpensTheIssueOfItsBaseBranch() throws {
        let url = try link(.project(app), in: workspace(), found: ["ACME-1": Self.issue("ACME-1"), "ACME-7": Self.issue("ACME-7")])

        #expect(url.absoluteString == "https://acme.atlassian.net/browse/ACME-7")
    }

    // catches: a command without space= opening nothing, or the Scratchpad, instead of the selected space
    @Test func withoutASpaceItOpensTheIssueOfTheSelectedSpace() throws {
        let url = try link(nil, in: workspace(selecting: .worktree(feature)), found: ["ACME-1": Self.issue("ACME-1")])

        #expect(url.absoluteString == "https://acme.atlassian.net/browse/ACME-1")
    }

    // catches: a moved issue linking the key from Jira's reply instead of the key the branch asked for
    @Test func aMovedIssueLinksTheKeyTheBranchAskedFor() throws {
        let url = try link(.worktree(feature), in: workspace(), found: ["ACME-1": Self.issue("PLAT-9")])

        #expect(url.absoluteString == "https://acme.atlassian.net/browse/ACME-1")
    }

    // catches: the Scratchpad falling through to the selected project's issue
    @Test func theScratchpadHasNoIssue() throws {
        let workspace = try workspace()

        #expect(error { () throws(CommandError) in try link(.scratchpad, in: workspace, found: ["ACME-7": Self.issue("ACME-7")]) }
            == .invalidArguments("the Scratchpad has no Jira issue"))
        let scratchpad = try self.workspace(selecting: .scratchpad)
        #expect(error { () throws(CommandError) in try link(nil, in: scratchpad, found: ["ACME-7": Self.issue("ACME-7")]) }
            == .invalidArguments("the Scratchpad has no Jira issue"))
    }

    // catches: a branch whose key Jira did not find opening a guessed URL
    @Test func aBranchWithoutAnIssueFails() throws {
        let workspace = try workspace()

        #expect(error { () throws(CommandError) in try link(.worktree(feature), in: workspace, found: [:]) }
            == .invalidArguments("this space has no Jira issue"))
        #expect(error { () throws(CommandError) in try link(.worktree("/w/app/plain"), in: workspace, found: ["ACME-1": Self.issue("ACME-1")]) }
            == .invalidArguments("this space has no Jira issue"))
    }

    // catches: a detached checkout matching a key inside its commit hash or path
    @Test func aDetachedCheckoutFails() throws {
        let workspace = try workspace()

        #expect(error { () throws(CommandError) in try link(.worktree("/w/app/detached"), in: workspace, found: ["ACME-1": Self.issue("ACME-1")]) }
            == .invalidArguments("this space has no Jira issue"))
    }

    // catches: a missing site producing a relative or empty URL instead of an error
    @Test func withoutASiteItFails() throws {
        let workspace = try workspace()

        #expect(error { () throws(CommandError) in try link(.worktree(feature), in: workspace, found: ["ACME-1": Self.issue("ACME-1")], site: nil) }
            == .invalidArguments("set the Jira site in Settings > Jira"))
    }

    // catches: the rows dropping the issue or its icon, so the badge and the menu item never show
    @Test func rowsCarryTheIssueAndIconOfTheirBranch() {
        let icon = NSImage(size: NSSize(width: 16, height: 16))
        let jira = JiraRowIssue(issue: Self.issue("ACME-1"), icon: icon)
        let issues: (String) -> JiraRowIssue? = { $0 == "ACME-1/feature" ? jira : nil }
        let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
        let row = WorktreeRow(Worktree(path: feature, head: "abc1234", branch: "ACME-1/feature", isPrunable: false), isMissing: false, jiraIssues: issues)
        let rows = RepositoryRows(base: base, worktrees: [row], jiraIssues: issues)

        #expect(row.jiraIssue?.issue.key.rawValue == "ACME-1")
        #expect(row.jiraIssue?.icon === icon)
        #expect(rows.baseJiraIssue == nil)
        #expect(SidebarRow.worktree(row).jiraIssue == jira)
        #expect(SidebarRow.worktree(row).accessibilityValue == "Jira issue ACME-1")
    }

    // catches: the menu title or tooltip naming the wrong key or dropping the status
    @Test func theTitleAndTooltipNameTheIssue() {
        #expect(Self.issue("ACME-1").openTitle == "Open Jira Issue ACME-1")
        #expect(Self.issue("ACME-1").help == "ACME-1: Fix login — In Progress")
    }

    // Catches: branch text such as a query, a fragment or a ".." segment reaching the opened URL
    @Test func hostileBranchTextNeverChangesTheOpenedUrl() throws {
        let branches = [
            "feature/ACME-1?next=https://evil.example/#x",
            "ACME-1/../../admin",
            "ACME-1%2f..%2fadmin",
            "ACME-1\nACME-2",
            "-oProxyCommand=ACME-1",
        ]
        for branch in branches {
            var workspace = Workspace()
            workspace.add(folder: "/work/app")
            workspace.update([Worktree(path: "/w/app/odd", head: "abc1234", branch: branch, isPrunable: false)], of: app)
            let url = try link(.worktree("/w/app/odd"), in: workspace, found: ["ACME-1": Self.issue("ACME-1"), "ACME-2": Self.issue("ACME-2")])

            #expect(url.absoluteString == "https://acme.atlassian.net/browse/ACME-1", "branch \(branch)")
        }
    }

    // Catches: the opened key differing from the key the row's badge shows when a branch names several keys
    @Test func theOpenedKeyIsTheOneTheRowShows() throws {
        var refresh = JiraRefresh()
        let known = [Self.issue("ACME-2"), Self.issue("ACME-1")]
        refresh.apply(Dictionary(uniqueKeysWithValues: known.map { ($0.key, $0) }), asked: [], at: .now)
        let branch = "ACME-9/then-ACME-2-and-ACME-1"
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.update([Worktree(path: "/w/app/multi", head: "abc1234", branch: branch, isPrunable: false)], of: app)
        let url = try JiraIssueLink.url(
            of: .worktree("/w/app/multi"),
            in: workspace,
            issue: { refresh.issue(forBranch: $0.rawValue) },
            browseURL: { URL(string: "https://acme.atlassian.net/browse/\($0.key.rawValue)") },
        )

        #expect(refresh.issue(forBranch: branch)?.key.rawValue == "ACME-2")
        #expect(url.lastPathComponent == "ACME-2")
    }

    // Catches: a path outside every project, or a worktree path with dot segments, resolving to some project's issue
    @Test func aPathOutsideTheProjectsHasNoIssue() throws {
        let workspace = try workspace()
        let found = ["ACME-1": Self.issue("ACME-1"), "ACME-7": Self.issue("ACME-7")]

        for path in ["/etc/passwd", "/w/app/feature/../feature", "/w/app/feature/", "/w/app", "/"] {
            #expect(
                error { () throws(CommandError) in try link(.worktree(path), in: workspace, found: found) }
                    == .invalidArguments("this space has no Jira issue"),
                "path \(path)",
            )
        }
        #expect(error { () throws(CommandError) in try link(.project(ProjectID(rawValue: 99)), in: workspace, found: found) }
            == .invalidArguments("this space has no Jira issue"))
    }

    // Catches: the grouped sidebar lists, outside the project tree, dropping the issue so no badge or menu item shows
    @Test func everyGroupingCarriesTheIssueOfABaseAndAWorktreeRow() {
        let project = Project(id: app, name: "app", folder: "/work/app")
        let jira = JiraRowIssue(issue: Self.issue("ACME-1"), icon: nil)
        let issues: (String) -> JiraRowIssue? = { $0.contains("ACME-1") ? jira : nil }
        let base = Worktree(path: "/work/app", head: "abc1234", branch: "ACME-1-base", isPrunable: false)
        let row = WorktreeRow(Worktree(path: feature, head: "abc1234", branch: "ACME-1/feature", isPrunable: false), isMissing: false, jiraIssues: issues)
        let model = WorkspaceModel()
        model.projects = [project]
        model.repositories = [app: RepositoryRows(base: base, worktrees: [row], jiraIssues: issues)]

        for grouping in [SidebarGrouping.project, .none, .status, .pullRequest] {
            model.groupBy = grouping
            let shown = SidebarRow.rows(for: model, collapsed: []).filter { $0.space != nil }

            #expect(shown.count == 2, "\(grouping)")
            #expect(shown.allSatisfy { $0.jiraIssue == jira }, "\(grouping)")
        }
        #expect(SidebarRow.header(project, isExpanded: true, isBusy: false).jiraIssue == nil)
        #expect(SidebarRow.project(project, isMissing: false).jiraIssue == nil)
    }

    // Catches: an issue changing a row's identity, which would restart its animations, or a changed status not re-rendering the row
    @Test func anIssueKeepsTheRowIdentityAndAChangedStatusChangesTheRow() {
        let project = Project(id: app, name: "app", folder: "/work/app")
        let open = JiraRowIssue(issue: Self.issue("ACME-1"), icon: nil)
        let done = JiraRowIssue(
            issue: JiraIssue(key: open.issue.key, summary: "Fix login", typeName: "Bug", typeIcon: nil, status: "Done", category: .done),
            icon: nil,
        )

        let plain = SidebarRow.base(project, label: "main", pullRequest: nil)
        #expect(SidebarRow.base(project, label: "main", pullRequest: nil, jiraIssue: open).id == plain.id)
        #expect(SidebarRow.base(project, label: "main", pullRequest: nil, jiraIssue: open) != plain)
        #expect(SidebarRow.base(project, label: "main", pullRequest: nil, jiraIssue: open) != .base(project, label: "main", pullRequest: nil, jiraIssue: done))
    }

    // Catches: the issue replacing the pull request in the VoiceOver value, or a deleting row announcing the issue
    @Test func theSpokenValueNamesBothTheIssueAndThePullRequest() {
        let jira = JiraRowIssue(issue: Self.issue("ACME-1"), icon: nil)
        let issues: (String) -> JiraRowIssue? = { _ in jira }
        let both = WorktreeRow(
            Worktree(path: feature, head: "abc1234", branch: "ACME-1/feature", isPrunable: false),
            isMissing: false,
            pullRequests: ["ACME-1/feature": pullRequest(4)],
            jiraIssues: issues,
        )
        let doomed = WorktreeRow(
            Worktree(path: feature, head: "abc1234", branch: "ACME-1/feature", isPrunable: false),
            isMissing: false,
            isDeleting: true,
            jiraIssues: issues,
        )

        #expect(SidebarRow.worktree(both).accessibilityValue == "Jira issue ACME-1, Pull request 4, ready to merge")
        #expect(SidebarRow.worktree(doomed).accessibilityValue == "Deleting")
    }
}
