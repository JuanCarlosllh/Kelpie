import Foundation

/// A pull request or an issue on GitHub, by its number in a repository.
public struct GitHubNumber: Hashable, Sendable {
    public let owner: String
    public let repository: String
    public let number: Int

    /// GitHub reads owners and repositories in any letter case, so a number keeps neither.
    public init(owner: String, repository: String, number: Int) {
        self.owner = owner.lowercased()
        self.repository = repository.lowercased()
        self.number = number
    }
}

/// What a chip shows of a pull request or an issue.
public struct GitHubItem: Equatable, Sendable {
    public enum Kind: Sendable {
        case pullRequest, issue
    }

    public enum State: Sendable {
        case open, draft, merged, closed
    }

    public let kind: Kind
    public let title: String
    public let state: State
    public let author: String?
    public let updated: Date?
    /// Nil for an issue, and for a pull request without checks.
    public let checks: CheckOutcome?

    public init(kind: Kind, title: String, state: State, author: String?, updated: Date?, checks: CheckOutcome?) {
        self.kind = kind
        self.title = title
        self.state = state
        self.author = author
        self.updated = updated
        self.checks = checks
    }
}

public extension GitHubReference {
    /// A link to a pull request or an issue names one. A commit or a file has no number.
    var number: GitHubNumber? {
        switch item {
        case let .pullRequest(number), let .issue(number): GitHubNumber(owner: owner, repository: repository, number: number)
        case .commit, .file: nil
        }
    }
}

/// Which items the conversations' links show are due, by the rules the Jira refresh keeps: ten minutes between two asks,
/// and a wait after a failure that doubles from two minutes up to ten.
public struct GitHubItemRefresh: Sendable {
    public static let maximumAge: Duration = .seconds(600)
    public static let firstBackoff: Duration = .seconds(120)

    public private(set) var items: [GitHubNumber: GitHubItem] = [:]
    private var readAt: [GitHubNumber: ContinuousClock.Instant] = [:]
    private var error: PullRequestError?
    private var backingOffUntil: ContinuousClock.Instant?
    private var nextBackoff = firstBackoff

    public init() {}

    public func due(_ numbers: Set<GitHubNumber>, now: ContinuousClock.Instant) -> [GitHubNumber] {
        if let until = backingOffUntil, now < until { return [] }
        return numbers.filter { number in readAt[number].map { now - $0 >= Self.maximumAge } ?? true }
            .sorted { ($0.owner, $0.repository, $0.number) < ($1.owner, $1.repository, $1.number) }
    }

    /// An item asked for that GitHub did not return counts as read, so a private one is not asked for on every poll.
    public mutating func apply(_ found: [GitHubNumber: GitHubItem], asked: [GitHubNumber], at now: ContinuousClock.Instant) {
        for number in asked {
            readAt[number] = now
            items[number] = found[number]
        }
        error = nil
        nextBackoff = Self.firstBackoff
        backingOffUntil = nil
    }

    /// Returns true when the error differs from the last one, so it is logged once.
    @discardableResult
    public mutating func fail(_ error: PullRequestError, at now: ContinuousClock.Instant) -> Bool {
        defer { self.error = error }
        backingOffUntil = now + nextBackoff
        nextBackoff = min(nextBackoff * 2, Self.maximumAge)
        return self.error != error
    }

    public func hasAsked(_ number: GitHubNumber) -> Bool {
        readAt[number] != nil
    }

    public mutating func keep(only numbers: Set<GitHubNumber>) {
        items = items.filter { numbers.contains($0.key) }
        readAt = readAt.filter { numbers.contains($0.key) }
    }
}
