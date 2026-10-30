import KelpieCore

struct WorktreeRow: Identifiable, Equatable {
    let path: String
    let name: String
    let detail: String
    let isMissing: Bool

    var id: String {
        path
    }

    init(_ worktree: Worktree, isMissing: Bool) {
        path = worktree.path
        name = worktree.path.split(separator: "/").last.map(String.init) ?? "/"
        detail = worktree.branch ?? "detached at \(worktree.head.prefix(7))"
        self.isMissing = isMissing
    }
}

struct RepositoryRows: Equatable {
    let baseLabel: String
    let worktrees: [WorktreeRow]

    init(base: Worktree, worktrees: [WorktreeRow]) {
        baseLabel = base.branch ?? String(base.head.prefix(7))
        self.worktrees = worktrees
    }
}
