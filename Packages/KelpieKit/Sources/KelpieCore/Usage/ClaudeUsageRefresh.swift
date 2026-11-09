import Foundation

/// The last usage read and when to ask again. The endpoint limits its callers, so polls are sparse and a refusal backs off.
public struct ClaudeUsageRefresh: Sendable {
    public static let pollInterval: Duration = .seconds(300)
    /// The shortest gap for an ask the user started, as opening the popover or the refresh button.
    public static let minimumAge: Duration = .seconds(60)
    public static let longestBackoff: Duration = .seconds(1800)

    public private(set) var usage: ClaudeUsage?
    public private(set) var error: ClaudeUsageError?
    public private(set) var updatedAt: Date?
    private var lastAsk: ContinuousClock.Instant?
    private var notBefore: ContinuousClock.Instant?
    private var refusals = 0

    public init() {}

    public func isDue(now: ContinuousClock.Instant, asked: Bool = false) -> Bool {
        if let notBefore, now < notBefore { return false }
        guard let lastAsk else { return true }
        return now >= lastAsk + (asked ? Self.minimumAge : Self.pollInterval)
    }

    public mutating func apply(_ usage: ClaudeUsage, at now: ContinuousClock.Instant, date: Date) {
        self.usage = usage
        error = nil
        updatedAt = date
        lastAsk = now
        notBefore = nil
        refusals = 0
    }

    /// Keeps the last usage. Returns true when the error is new, so it is logged once.
    @discardableResult
    public mutating func fail(_ error: ClaudeUsageError, at now: ContinuousClock.Instant) -> Bool {
        lastAsk = now
        if case let .rateLimited(retryAfter) = error {
            refusals += 1
            notBefore = now + max(Self.minimumAge, retryAfter ?? Self.backoff(after: refusals))
        } else {
            notBefore = now + Self.minimumAge
        }
        defer { self.error = error }
        return self.error != error
    }

    /// 5, 10 and 20 minutes, then 30 minutes for as long as the refusals last.
    static func backoff(after refusals: Int) -> Duration {
        min(pollInterval * (1 << min(max(refusals - 1, 0), 3)), longestBackoff)
    }
}
