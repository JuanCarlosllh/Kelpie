import KelpieCore
@testable import KelpieUI
import Testing

/// A right-click on a worker offers what Kelpie knows of its branch, as the sidebar does for the same worktree, and goes to it as Command-click does.
@MainActor
struct WorkerRowMenuTests {
    private let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
    private let checkout = Worktree(path: "/w/app/acme-7-fix-login", head: "def5678", branch: "ACME-7-fix-login", isPrunable: false)
    private let issue = JiraIssue(
        key: JiraIssueKey("ACME-7")!, summary: "Fix login", typeName: "Bug", typeIcon: nil, status: "In Progress", category: .inProgress,
    )

    private func worker(pullRequests: [Int] = []) -> WorkerSnapshot {
        let found = pullRequests.map { WorkerPullRequest(number: $0, url: "https://github.com/acme/app/pull/\($0)", state: "open", checks: nil) }
        return WorkerSnapshot(
            terminal: TerminalID(rawValue: 3), project: "app", worktree: checkout.path, branch: "ACME-7-fix-login", agent: .running, pullRequests: found,
        )
    }

    @Test func aWorkerWithAnIssueAndAPullRequestOffersThemAll() {
        let model = WorkspaceModel()
        let row = WorktreeRow(checkout, isMissing: false, pullRequests: ["ACME-7-fix-login": pullRequest(42)]) { _ in
            JiraRowIssue(issue: issue, icon: nil)
        }
        model.repositories = [ProjectID(rawValue: 1): RepositoryRows(base: base, worktrees: [row])]
        let space = Space.worktree(checkout.path).argument

        #expect(model.menu(for: worker(pullRequests: [42])) == [
            WorkerRowMenuItem(title: "Copy Branch", action: .copy("ACME-7-fix-login")),
            WorkerRowMenuItem(title: "Copy Issue Key", action: .copy("ACME-7")),
            WorkerRowMenuItem(title: "Open Jira Issue ACME-7", action: .run(.openJiraIssue, ["space": space])),
            WorkerRowMenuItem(title: "Open Pull Request #42", action: .run(.openPullRequest, ["space": space, "number": "42"])),
            WorkerRowMenuItem(title: "Show Worktree", action: .run(.selectTerminal, ["terminal": "3"])),
        ])
    }

    @Test func aWorkerWhoseTaskOpenedSeveralPullRequestsOffersEachOne() {
        let model = WorkspaceModel()
        model.repositories = [ProjectID(rawValue: 1): RepositoryRows(base: base, worktrees: [WorktreeRow(checkout, isMissing: false)])]
        let space = Space.worktree(checkout.path).argument

        #expect(model.menu(for: worker(pullRequests: [42, 43])).map(\.title) == [
            "Copy Branch", "Open Pull Request #42", "Open Pull Request #43", "Show Worktree",
        ])
        #expect(model.menu(for: worker(pullRequests: [42, 43]))[2].action == .run(.openPullRequest, ["space": space, "number": "43"]))
    }

    @Test func aWorkerWithoutAnIssueOrAPullRequestCopiesItsBranchAndShowsItsWorktree() {
        let model = WorkspaceModel()
        model.repositories = [ProjectID(rawValue: 1): RepositoryRows(base: base, worktrees: [WorktreeRow(checkout, isMissing: false)])]

        #expect(model.menu(for: worker()) == [
            WorkerRowMenuItem(title: "Copy Branch", action: .copy("ACME-7-fix-login")),
            WorkerRowMenuItem(title: "Show Worktree", action: .run(.selectTerminal, ["terminal": "3"])),
        ])
    }
}
