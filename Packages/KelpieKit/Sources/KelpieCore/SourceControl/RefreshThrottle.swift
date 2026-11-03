/// The first event fires after `delay` and later ones never push it back, so steady writes cannot starve a refresh. Events during a run ask for one more.
public struct RefreshThrottle: Sendable {
    public static let delay: Duration = .milliseconds(500)

    private var due: ContinuousClock.Instant?
    private var isRunning = false
    private var isPending = false

    public init() {}

    /// When to fire, or nil when a fire is already due or a run will follow.
    public mutating func event(at now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        if isRunning {
            isPending = true
            return nil
        }
        guard due == nil else { return nil }
        due = now + Self.delay
        return due
    }

    public mutating func fire() {
        due = nil
        isRunning = true
    }

    /// When to fire again, if events came during the run.
    public mutating func finished(at now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        isRunning = false
        guard isPending else { return nil }
        isPending = false
        due = now + Self.delay
        return due
    }
}
