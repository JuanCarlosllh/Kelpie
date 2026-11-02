/// The activity of each pull request the inspector showed, and when to ask GitHub again.
public struct PullRequestActivityRefresh: Sendable {
    public private(set) var activities: [String: PullRequestActivity] = [:]
    public private(set) var errors: [String: PullRequestError] = [:]
    private var asked: [String: ContinuousClock.Instant] = [:]
    /// Nil until the sidebar first reports its pull requests.
    private var kept: Set<String>?

    public init() {}

    public func isDue(_ id: String, now: ContinuousClock.Instant) -> Bool {
        asked[id].map { now - $0 >= PullRequestRefresh.minimumAge } ?? true
    }

    /// A reply that lands after the sidebar dropped its pull request is not stored.
    public mutating func apply(_ activity: PullRequestActivity, at now: ContinuousClock.Instant) {
        guard isKept(activity.id) else { return }
        activities[activity.id] = activity
        errors[activity.id] = nil
        asked[activity.id] = now
    }

    /// Keeps the last activity. Returns true when the error is new, so it is logged once.
    public mutating func fail(_ error: PullRequestError, of id: String, at now: ContinuousClock.Instant) -> Bool {
        guard isKept(id) else { return false }
        asked[id] = now
        defer { errors[id] = error }
        return errors[id] != error
    }

    public mutating func keep(only ids: Set<String>) {
        kept = ids
        activities = activities.filter { ids.contains($0.key) }
        errors = errors.filter { ids.contains($0.key) }
        asked = asked.filter { ids.contains($0.key) }
    }

    private func isKept(_ id: String) -> Bool {
        kept?.contains(id) ?? true
    }
}
