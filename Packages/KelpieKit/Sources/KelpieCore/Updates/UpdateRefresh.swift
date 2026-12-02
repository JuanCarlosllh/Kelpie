/// When to ask GitHub for a newer release. GitHub allows 60 unsigned requests an hour, so checks are sparse and failures back off.
public struct UpdateRefresh: Sendable {
    public static let interval: Duration = .seconds(4 * 3600)
    public static let firstBackoff: Duration = .seconds(600)

    public private(set) var error: UpdateError?
    private var lastCheck: ContinuousClock.Instant?
    private var notBefore: ContinuousClock.Instant?
    private var failures = 0

    public init() {}

    public static func isAutomatic(_ values: SettingValues) -> Bool {
        (values.effective(SettingDescriptor.updateAutomatically.key) ?? SettingDescriptor.updateAutomatically.fallback) == .bool(true)
    }

    public func isDue(now: ContinuousClock.Instant) -> Bool {
        if let notBefore { return now >= notBefore }
        guard let lastCheck else { return true }
        return now >= lastCheck + Self.interval
    }

    public mutating func succeed(at now: ContinuousClock.Instant) {
        lastCheck = now
        notBefore = nil
        failures = 0
        error = nil
    }

    /// Returns true when the error is new, so it is logged once.
    @discardableResult
    public mutating func fail(_ error: UpdateError, at now: ContinuousClock.Instant) -> Bool {
        failures += 1
        lastCheck = now
        notBefore = now + Self.backoff(after: failures)
        defer { self.error = error }
        return self.error != error
    }

    /// 10, 20, 40 minutes and so on, never longer than the interval.
    static func backoff(after failures: Int) -> Duration {
        min(firstBackoff * (1 << min(max(failures - 1, 0), 5)), interval)
    }
}
