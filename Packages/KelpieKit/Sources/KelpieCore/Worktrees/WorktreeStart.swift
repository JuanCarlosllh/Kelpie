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
    /// The local branch opened for `origin/NAME`, when it points at another commit.
    public let opened: LocalBranchDifference?

    public init(unfetched: String? = nil, opened: LocalBranchDifference? = nil) {
        self.unfetched = unfetched
        self.opened = opened
    }

    public var note: String? {
        if let opened { return opened.note }
        return unfetched.map { "\($0) could not be fetched, so the worktree starts at its last fetched commit" }
    }
}

/// The commits that only a local branch, or only its namesake on origin, holds.
public struct LocalBranchDifference: Equatable, Sendable {
    public let branch: String
    public let ahead: Int
    public let behind: Int

    public init(branch: String, ahead: Int, behind: Int) {
        self.branch = branch
        self.ahead = ahead
        self.behind = behind
    }

    var note: String {
        let parts = [ahead > 0 ? "\(Self.commits(ahead)) ahead of" : nil, behind > 0 ? "\(Self.commits(behind)) behind" : nil]
        return "the local branch \(branch) was opened, which is \(parts.compactMap(\.self).joined(separator: " and ")) origin/\(branch)"
    }

    private static func commits(_ count: Int) -> String {
        count == 1 ? "1 commit" : "\(count) commits"
    }
}
