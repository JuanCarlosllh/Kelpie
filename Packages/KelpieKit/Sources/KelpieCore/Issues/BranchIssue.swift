/// What a tracker knows about the issue a branch names.
public enum BranchIssue: Equatable, Sendable {
    /// The branch names no issue this tracker knows.
    case none
    case looking
    /// `settings` is the Settings section that holds the tracker's account.
    case notConfigured(message: String, settings: String)
    case unavailable(String)
    case found(tracker: String, IssueSummary)
}
