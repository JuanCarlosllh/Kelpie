/// What the inspector's Issue section shows, either a reason for no issue or the issue.
public struct IssuePanelSnapshot: Codable, Sendable, Equatable {
    public let space: String
    public let absence: String?
    public let message: String?
    public let tracker: String?
    public let key: String?
    public let isLoading: Bool
    public let problem: String?
    public let issue: IssueDetails?

    public init(
        space: String,
        absence: String? = nil,
        message: String? = nil,
        tracker: String? = nil,
        key: String? = nil,
        isLoading: Bool = false,
        problem: String? = nil,
        issue: IssueDetails? = nil,
    ) {
        self.space = space
        self.absence = absence
        self.message = message
        self.tracker = tracker
        self.key = key
        self.isLoading = isLoading
        self.problem = problem
        self.issue = issue
    }
}
