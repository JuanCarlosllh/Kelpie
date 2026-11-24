/// What one project knows about its pull requests, and when it should ask GitHub again.
public struct PullRequestRefresh: Sendable {
    public static let minimumAge: Duration = .seconds(15)
    /// Resolving a thread does not always move the pull request's `updatedAt`.
    public static let threadAge: Duration = .seconds(300)

    public private(set) var pullRequests: [String: PullRequest] = [:]
    private var asked: Asked?
    private var threadsRead: [String: ContinuousClock.Instant] = [:]
    private var error: PullRequestError?

    public init() {}

    public var lastError: PullRequestError? {
        error
    }

    public func hasAsked(_ branch: String) -> Bool {
        asked?.branches.contains(branch) ?? false
    }

    public func isDue(branches: Set<String>, prefixes: Set<String> = [], now: ContinuousClock.Instant) -> Bool {
        guard let asked else { return true }
        return asked.branches != branches || asked.prefixes != prefixes || now - asked.time >= Self.minimumAge
    }

    /// Returns the IDs whose review threads must be read, sorted.
    public mutating func apply(
        _ found: [String: PullRequest], branches: Set<String>, prefixes: Set<String> = [], at now: ContinuousClock.Instant,
    ) -> [String] {
        var next = found
        var needing: [String] = []
        for (branch, pullRequest) in found where pullRequest.needsThreads {
            if let threads = carriedThreads(of: pullRequest, previous: pullRequests[branch], now: now) {
                next[branch]?.threads = threads
            } else {
                needing.append(pullRequest.id)
            }
        }
        let ids = Set(next.values.map(\.id))
        threadsRead = threadsRead.filter { ids.contains($0.key) }
        pullRequests = next
        asked = Asked(branches: branches, prefixes: prefixes, time: now)
        error = nil
        return needing.sorted()
    }

    public mutating func apply(threads: [String: ReviewThreadTally], at now: ContinuousClock.Instant) {
        for (branch, pullRequest) in pullRequests {
            guard let tally = threads[pullRequest.id] else { continue }
            pullRequests[branch]?.threads = tally
            threadsRead[pullRequest.id] = now
        }
    }

    /// Keeps the last results. Returns true when the error is new, so it is logged once.
    public mutating func fail(_ error: PullRequestError, branches: Set<String>, prefixes: Set<String> = [], at now: ContinuousClock.Instant) -> Bool {
        asked = Asked(branches: branches, prefixes: prefixes, time: now)
        defer { self.error = error }
        return self.error != error
    }

    private struct Asked {
        let branches: Set<String>
        let prefixes: Set<String>
        let time: ContinuousClock.Instant
    }

    private func carriedThreads(of pullRequest: PullRequest, previous: PullRequest?, now: ContinuousClock.Instant) -> ReviewThreadTally? {
        guard let previous, previous.id == pullRequest.id, previous.updatedAt == pullRequest.updatedAt,
              let read = threadsRead[pullRequest.id], now - read < Self.threadAge
        else { return nil }
        return previous.threads
    }
}
