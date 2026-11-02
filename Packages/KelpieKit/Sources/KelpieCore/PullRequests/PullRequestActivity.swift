import Foundation

/// What the inspector shows of one pull request beyond the sidebar's summary.
public struct PullRequestActivity: Codable, Sendable, Equatable {
    public let id: String
    public let checks: [PullRequestCheck]
    /// Checks GitHub has beyond the ones fetched.
    public let moreChecks: Int
    public let reviews: [PullRequestReview]
    /// Users and teams asked for a review who have not answered.
    public let requested: [String]
    public let threads: [PullRequestThread]
    public let hasMoreThreads: Bool
    public let comments: [PullRequestComment]
    public let hasMoreComments: Bool
    /// The character of each emoji shortcode the comments use.
    public let emoji: [String: String]

    public init(
        id: String,
        checks: [PullRequestCheck],
        moreChecks: Int,
        reviews: [PullRequestReview],
        requested: [String],
        threads: [PullRequestThread],
        hasMoreThreads: Bool,
        comments: [PullRequestComment] = [],
        hasMoreComments: Bool = false,
        emoji: [String: String] = [:],
    ) {
        self.id = id
        self.checks = checks
        self.moreChecks = moreChecks
        self.reviews = reviews
        self.requested = requested
        self.threads = threads
        self.hasMoreThreads = hasMoreThreads
        self.comments = comments
        self.hasMoreComments = hasMoreComments
        self.emoji = emoji
    }

    /// Newest first. The ID breaks ties, so a refresh never swaps two posts.
    public var orderedComments: [PullRequestComment] {
        comments.sorted { left, right in
            left.createdAt == right.createdAt ? left.id < right.id : left.createdAt > right.createdAt
        }
    }

    /// Failing first, then running. The ID breaks ties, so matrix jobs keep their rows across refreshes.
    public var orderedChecks: [PullRequestCheck] {
        checks.sorted { left, right in
            if left.outcome != right.outcome { return left.outcome.rank < right.outcome.rank }
            let names = left.name.localizedStandardCompare(right.name)
            return names == .orderedSame ? left.id < right.id : names == .orderedAscending
        }
    }
}

public struct PullRequestCheck: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let outcome: CheckOutcome
    public let isRequired: Bool
    /// Set by the CI: `CheckRun.detailsUrl` or `StatusContext.targetUrl`.
    public let detailsURL: URL?
    /// GitHub's own page of a check run. Commit statuses have none.
    public let pageURL: URL?
    /// The workflow of a GitHub Actions job, or the app that ran the check.
    public let source: String?
    /// The check run's title or the status's description.
    public let summary: String?
    public let startedAt: Date?
    public let completedAt: Date?

    public init(
        id: String,
        name: String,
        outcome: CheckOutcome,
        isRequired: Bool,
        detailsURL: URL?,
        pageURL: URL?,
        source: String? = nil,
        summary: String? = nil,
        startedAt: Date? = nil,
        completedAt: Date? = nil,
    ) {
        self.id = id
        self.name = name
        self.outcome = outcome
        self.isRequired = isRequired
        self.detailsURL = detailsURL
        self.pageURL = pageURL
        self.source = source
        self.summary = summary
        self.startedAt = startedAt
        self.completedAt = completedAt
    }

    /// GitHub's Details button opens the CI's page, so an https one goes first.
    public func link(pullRequest: URL) -> URL? {
        if let detailsURL, detailsURL.scheme == "https" { return detailsURL }
        return GitHubLink.page(pageURL) ?? GitHubLink.page(pullRequest.appending(path: "checks"))
    }
}

public struct PullRequestReview: Codable, Sendable, Equatable {
    public let login: String
    public let verdict: ReviewVerdict

    public init(login: String, verdict: ReviewVerdict) {
        self.login = login
        self.verdict = verdict
    }
}

public enum ReviewVerdict: String, Codable, Sendable, CaseIterable {
    case approved, changesRequested
}

public struct PullRequestThread: Codable, Sendable, Equatable {
    public let id: String
    public let path: String
    public let line: Int?
    public let isFileLevel: Bool
    /// Nil when the account is gone.
    public let author: String?
    public let excerpt: String
    public let isOutdated: Bool
    public let isByBot: Bool
    public let url: URL?

    public init(
        id: String,
        path: String,
        line: Int?,
        isFileLevel: Bool,
        author: String?,
        excerpt: String,
        isOutdated: Bool,
        isByBot: Bool,
        url: URL?,
    ) {
        self.id = id
        self.path = path
        self.line = line
        self.isFileLevel = isFileLevel
        self.author = author
        self.excerpt = excerpt
        self.isOutdated = isOutdated
        self.isByBot = isByBot
        self.url = url
    }

    public var link: URL? {
        GitHubLink.page(url)
    }
}

private extension CheckOutcome {
    var rank: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}
