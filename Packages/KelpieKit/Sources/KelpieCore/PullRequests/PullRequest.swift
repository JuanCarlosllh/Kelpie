import Foundation

public struct PullRequest: Sendable, Equatable {
    public let id: String
    public let number: Int
    public let title: String
    public let url: URL
    public let state: PullRequestState
    public let isDraft: Bool
    public let updatedAt: Date
    public let mergeable: Mergeable
    public let mergeState: MergeStateStatus
    /// Nil when the repository has no CI, which is not the same as checks running.
    public let checks: CheckState?
    public let details: PullRequestDetails
    /// Nil when the threads were not looked up, which is not the same as none.
    public var threads: ReviewThreadTally?

    public init(
        id: String,
        number: Int,
        title: String,
        url: URL,
        state: PullRequestState,
        isDraft: Bool,
        updatedAt: Date,
        mergeable: Mergeable,
        mergeState: MergeStateStatus,
        checks: CheckState?,
        details: PullRequestDetails,
        threads: ReviewThreadTally? = nil,
    ) {
        self.id = id
        self.number = number
        self.title = title
        self.url = url
        self.state = state
        self.isDraft = isDraft
        self.updatedAt = updatedAt
        self.mergeable = mergeable
        self.mergeState = mergeState
        self.checks = checks
        self.details = details
        self.threads = threads
    }

    public var status: PullRequestStatus {
        .evaluate(self)
    }

    /// The URL arrives over the network, so only a GitHub page may reach the browser.
    public var webURL: URL? {
        url.scheme == "https" && url.host() == "github.com" ? url : nil
    }

    public var needsThreads: Bool {
        PullRequestStatus.ignoringThreads(self) == .blocked
    }

    /// GitHub keeps every PR ever opened from a branch. The open one is the branch's, else the newest.
    public static func current(of candidates: [PullRequest]) -> PullRequest? {
        candidates.first { $0.state == .open } ?? candidates.max { $0.updatedAt < $1.updatedAt }
    }
}

public struct ReviewThreadTally: Sendable, Equatable {
    public let unresolved: Int
    public let unresolvedByBots: Int

    public var unresolvedByOthers: Int {
        unresolved - unresolvedByBots
    }

    public init(unresolved: Int, unresolvedByBots: Int) {
        self.unresolved = unresolved
        self.unresolvedByBots = unresolvedByBots
    }
}

public enum PullRequestState: String, Sendable, CaseIterable {
    case open = "OPEN"
    case merged = "MERGED"
    case closed = "CLOSED"
}

public enum Mergeable: String, Sendable, CaseIterable {
    case mergeable = "MERGEABLE"
    case conflicting = "CONFLICTING"
    case unknown = "UNKNOWN"
}

/// GitHub's own verdict on a merge. A null review decision can still be blocked by branch protection.
public enum MergeStateStatus: String, Sendable, CaseIterable {
    case clean = "CLEAN"
    case unstable = "UNSTABLE"
    case hasHooks = "HAS_HOOKS"
    case behind = "BEHIND"
    case blocked = "BLOCKED"
    case dirty = "DIRTY"
    case unknown = "UNKNOWN"
}

public enum CheckState: String, Sendable, CaseIterable {
    case expected = "EXPECTED"
    case error = "ERROR"
    case failure = "FAILURE"
    case pending = "PENDING"
    case success = "SUCCESS"
}
