import AppKit
import KelpieCore

struct JiraRowIssue: Equatable {
    let issue: JiraIssue
    let icon: NSImage?
}

struct WorktreeRow: Identifiable, Equatable {
    let path: String
    let name: String
    let detail: String
    let isMissing: Bool
    let isDeleting: Bool
    let isDetached: Bool
    let pullRequest: PullRequest?
    let jiraIssue: JiraRowIssue?

    var id: String {
        path
    }

    init(
        _ worktree: Worktree,
        isMissing: Bool,
        isDeleting: Bool = false,
        pullRequests: [String: PullRequest] = [:],
        jiraIssues: (String) -> JiraRowIssue? = { _ in nil },
    ) {
        path = worktree.path
        name = worktree.path.utf8.split(separator: UInt8(ascii: "/")).last.flatMap { String($0) } ?? "/"
        detail = worktree.checkout
        self.isMissing = isMissing
        self.isDeleting = isDeleting
        isDetached = worktree.isDetached
        pullRequest = worktree.branch.flatMap { pullRequests[$0] }
        jiraIssue = worktree.branch.flatMap(jiraIssues)
    }
}

extension Worktree {
    var checkout: String {
        branch ?? rebasing.map { "rebasing \($0)" } ?? "detached at \(head.prefix(7))"
    }
}

struct RepositoryRows: Equatable {
    let baseLabel: String
    let basePullRequest: PullRequest?
    let baseJiraIssue: JiraRowIssue?
    let worktrees: [WorktreeRow]

    init(base: Worktree, worktrees: [WorktreeRow], pullRequests: [String: PullRequest] = [:], jiraIssues: (String) -> JiraRowIssue? = { _ in nil }) {
        baseLabel = base.branch ?? String(base.head.prefix(7))
        basePullRequest = base.branch.flatMap { pullRequests[$0] }
        baseJiraIssue = base.branch.flatMap(jiraIssues)
        self.worktrees = worktrees.filter { !$0.isDetached } + worktrees.filter(\.isDetached)
    }
}
