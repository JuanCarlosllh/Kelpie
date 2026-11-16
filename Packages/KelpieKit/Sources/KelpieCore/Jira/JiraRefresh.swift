public struct JiraRefresh: Sendable {
    public static let maximumAge: Duration = .seconds(600)
    public static let firstBackoff: Duration = .seconds(120)

    public private(set) var issues: [JiraIssueKey: JiraIssue] = [:]
    private var readAt: [JiraIssueKey: ContinuousClock.Instant] = [:]
    private var error: JiraError?
    private var backingOffUntil: ContinuousClock.Instant?
    /// Jira named this wait itself, so a success of an older request does not end it.
    private var rateLimitedUntil: ContinuousClock.Instant?
    private var nextBackoff: Duration = firstBackoff

    public init() {}

    public var lastError: JiraError? {
        error
    }

    public func isWaiting(at now: ContinuousClock.Instant) -> Bool {
        [backingOffUntil, rateLimitedUntil].contains { $0.map { now < $0 } ?? false }
    }

    public func due(_ keys: Set<JiraIssueKey>, now: ContinuousClock.Instant) -> [JiraIssueKey] {
        if isWaiting(at: now) { return [] }
        return keys.filter { key in
            guard let read = readAt[key] else { return true }
            return now - read >= Self.maximumAge
        }.sorted()
    }

    public mutating func apply(_ found: [JiraIssueKey: JiraIssue], asked: [JiraIssueKey], at now: ContinuousClock.Instant) {
        for key in asked {
            readAt[key] = now
            issues[key] = found[key]
        }
        for (key, issue) in found {
            readAt[key] = now
            issues[key] = issue
        }
        error = nil
        nextBackoff = Self.firstBackoff
        backingOffUntil = nil
    }

    /// Returns true when the error differs from the last one, so it is logged once.
    @discardableResult
    public mutating func fail(_ error: JiraError, at now: ContinuousClock.Instant) -> Bool {
        defer { self.error = error }
        if case let .rateLimited(retryAfter?) = error {
            rateLimitedUntil = now + retryAfter
        } else {
            backingOffUntil = now + nextBackoff
            nextBackoff = min(nextBackoff * 2, Self.maximumAge)
        }
        return self.error.map(Self.ignoringWait) != Self.ignoringWait(error)
    }

    private static func ignoringWait(_ error: JiraError) -> JiraError {
        if case .rateLimited = error { return .rateLimited(retryAfter: nil) }
        return error
    }

    public mutating func keep(only keys: Set<JiraIssueKey>) {
        issues = issues.filter { keys.contains($0.key) }
        readAt = readAt.filter { keys.contains($0.key) }
    }

    public func hasAsked(_ key: JiraIssueKey) -> Bool {
        readAt[key] != nil
    }

    public func issue(forBranch branch: String) -> JiraIssue? {
        JiraIssueKey.candidates(in: branch).lazy.compactMap { issues[$0] }.first
    }
}
