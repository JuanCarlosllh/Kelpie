public struct WorktreeDeletionRequest: Equatable, Sendable {
    public let path: String
    /// Nil deletes every branch of the worktree. Git forbids spaces in branch names, so the argument splits on them.
    public let branches: [String]?
    public let force: Bool

    public init(path: String, branches: [String]?, force: Bool) {
        self.path = path
        self.branches = branches
        self.force = force
    }

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        guard let path = rest.removeValue(forKey: "worktree") else { throw .invalidArguments("worktree is required") }
        guard path.hasPrefix("/") else { throw .invalidArguments("worktree must be a worktree path from kelpie state") }
        let branches = rest.removeValue(forKey: "branches").map { $0.split(separator: " ").map(String.init) }
        let force = try rest.takeFlag("force")
        try rest.rejectUnknown()
        self.init(path: Folder.realPath(path) ?? path, branches: branches, force: force)
    }
}
