/// The details of each issue the inspector showed, and when to ask its tracker again.
public struct IssueDetailsRefresh: Sendable {
    public static let minimumAge: Duration = .seconds(60)

    public private(set) var details: [IssueReference: IssueDetails] = [:]
    public private(set) var errors: [IssueReference: IssueError] = [:]
    private var nextAsk: [IssueReference: ContinuousClock.Instant] = [:]

    public init() {}

    public func isDue(_ reference: IssueReference, now: ContinuousClock.Instant) -> Bool {
        nextAsk[reference].map { now >= $0 } ?? true
    }

    public mutating func apply(_ details: IssueDetails, of reference: IssueReference, at now: ContinuousClock.Instant) {
        self.details[reference] = details
        errors[reference] = nil
        nextAsk[reference] = now + Self.minimumAge
    }

    /// Keeps the last details. Returns true when the error is new, so it is logged once.
    @discardableResult
    public mutating func fail(_ error: IssueError, of reference: IssueReference, at now: ContinuousClock.Instant) -> Bool {
        nextAsk[reference] = now + max(Self.minimumAge, error.retryAfter ?? .zero)
        defer { errors[reference] = error }
        return errors[reference] != error
    }

    public mutating func keep(only references: Set<IssueReference>) {
        details = details.filter { references.contains($0.key) }
        errors = errors.filter { references.contains($0.key) }
        nextAsk = nextAsk.filter { references.contains($0.key) }
    }
}
