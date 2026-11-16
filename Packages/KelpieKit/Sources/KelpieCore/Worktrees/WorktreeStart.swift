/// What a new worktree checks out.
public enum WorktreeStart: Equatable, Sendable {
    /// A new branch at a local branch or `origin/NAME`. Nil is origin's default branch, or the local main without origin.
    case newBranch(String, base: String? = nil)
    /// A local branch, or `origin/NAME`, which opens the local branch or creates one that tracks it.
    case existing(String)
}

public struct WorktreeAddition: Equatable, Sendable {
    /// The branch of origin that could not be fetched, so the worktree starts at its last fetched commit.
    public let unfetched: String?

    public init(unfetched: String? = nil) {
        self.unfetched = unfetched
    }

    public var note: String? {
        unfetched.map { "\($0) could not be fetched, so the worktree starts at its last fetched commit" }
    }
}
