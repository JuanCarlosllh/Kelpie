/// What `worktree.create` answers.
public struct CreatedWorktree: Codable, Sendable, Equatable {
    public let path: String
    public let branch: String
    /// Why the worktree may not start where the caller expects, such as a failed fetch of its base.
    public let note: String?

    public init(path: String, branch: String, note: String? = nil) {
        self.path = path
        self.branch = branch
        self.note = note
    }
}
