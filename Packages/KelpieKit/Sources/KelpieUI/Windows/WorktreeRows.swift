import KelpieCore

struct WorktreeRow: Identifiable, Equatable {
    let path: String
    let name: String
    let detail: String
    let isMissing: Bool
    let isDeleting: Bool
    let pullRequest: PullRequest?

    var id: String {
        path
    }

    init(_ worktree: Worktree, isMissing: Bool, isDeleting: Bool = false, pullRequests: [String: PullRequest] = [:]) {
        path = worktree.path
        name = worktree.path.split(separator: "/").last.map(String.init) ?? "/"
        detail = worktree.checkout
        self.isMissing = isMissing
        self.isDeleting = isDeleting
        pullRequest = worktree.branch.flatMap { pullRequests[$0] }
    }
}

extension Worktree {
    var checkout: String {
        branch ?? "detached at \(head.prefix(7))"
    }
}

struct RepositoryRows: Equatable {
    let baseLabel: String
    let basePullRequest: PullRequest?
    let worktrees: [WorktreeRow]

    init(base: Worktree, worktrees: [WorktreeRow], pullRequests: [String: PullRequest] = [:]) {
        baseLabel = base.branch ?? String(base.head.prefix(7))
        basePullRequest = base.branch.flatMap { pullRequests[$0] }
        self.worktrees = worktrees
    }
}
