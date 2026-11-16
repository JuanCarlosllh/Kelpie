/// An issue a tracker's search found, with the branch a worktree for it gets.
public struct IssueSuggestion: Equatable, Sendable, Identifiable {
    public let issue: IssueSummary
    public let branch: String

    public var id: String { issue.key }

    public init(issue: IssueSummary, branch: String) {
        self.issue = issue
        self.branch = branch
    }
}
