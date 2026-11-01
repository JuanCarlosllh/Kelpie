/// What the inspector's Pull Request section shows, either a reason for no pull request or the pull request.
public struct PullRequestPanelSnapshot: Codable, Sendable, Equatable {
    public let space: String
    public let absence: String?
    public let message: String?
    public let id: String?
    public let number: Int?
    public let isLoading: Bool
    public let problem: String?
    public let activity: PullRequestActivity?

    public init(
        space: String,
        absence: String? = nil,
        message: String? = nil,
        id: String? = nil,
        number: Int? = nil,
        isLoading: Bool = false,
        problem: String? = nil,
        activity: PullRequestActivity? = nil,
    ) {
        self.space = space
        self.absence = absence
        self.message = message
        self.id = id
        self.number = number
        self.isLoading = isLoading
        self.problem = problem
        self.activity = activity
    }
}
