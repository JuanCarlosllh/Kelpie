public struct WorktreeSnapshot: Codable, Sendable, Equatable {
    public let project: ProjectID
    public let path: String
    public let name: String
    public let branch: String?
    public let head: String
    public let isBase: Bool
    public let isMissing: Bool
    public let isDeleting: Bool
    public let pullRequest: PullRequestSnapshot?
    public let jiraIssue: JiraIssueSnapshot?
    public let sparseFolders: [String]?

    public init(
        project: ProjectID,
        worktree: Worktree,
        isBase: Bool,
        isMissing: Bool,
        isDeleting: Bool = false,
        pullRequest: PullRequest? = nil,
        jiraIssue: JiraIssueSnapshot? = nil,
    ) {
        self.project = project
        path = worktree.path
        name = worktree.path.split(separator: "/").last.map(String.init) ?? "/"
        branch = worktree.branch
        head = worktree.head
        self.isBase = isBase
        self.isMissing = isMissing
        self.isDeleting = isDeleting
        self.pullRequest = pullRequest.map(PullRequestSnapshot.init)
        self.jiraIssue = jiraIssue
        sparseFolders = worktree.sparseFolders
    }
}
