public struct PullRequestDetails: Sendable, Equatable {
    /// `owner/name` of the repository the pull request merges into.
    public let repository: String
    public let baseBranch: String
    /// Nil when the account is gone.
    public let author: String?
    /// Nil when the repository requires no review.
    public let reviewDecision: ReviewDecision?
    public let additions: Int
    public let deletions: Int
    /// Nil when the repository has no CI.
    public let checkCounts: CheckCounts?

    public init(
        repository: String,
        baseBranch: String,
        author: String?,
        reviewDecision: ReviewDecision?,
        additions: Int,
        deletions: Int,
        checkCounts: CheckCounts?,
    ) {
        self.repository = repository
        self.baseBranch = baseBranch
        self.author = author
        self.reviewDecision = reviewDecision
        self.additions = additions
        self.deletions = deletions
        self.checkCounts = checkCounts
    }
}

public enum ReviewDecision: String, Codable, Sendable, CaseIterable {
    case approved, changesRequested, reviewRequired
}

public struct CheckCounts: Codable, Sendable, Equatable {
    public var passed: Int
    public var failed: Int
    public var pending: Int
    public var skipped: Int

    public init(passed: Int = 0, failed: Int = 0, pending: Int = 0, skipped: Int = 0) {
        self.passed = passed
        self.failed = failed
        self.pending = pending
        self.skipped = skipped
    }
}
