/// What the inspector's Source Control section shows, either a reason for no lists or the lists.
public struct SourceControlPanelSnapshot: Codable, Sendable, Equatable {
    public let space: String
    public let absence: String?
    public let message: String?
    public let head: String?
    public let branch: String?
    /// Nil without a main or master branch, when only uncommitted changes are listed.
    public let base: String?
    public let problem: String?
    public let uncommitted: ChangeList?
    public let commits: [BranchCommit]?
    public let moreCommits: Int?
    public let branchFiles: ChangeList?
    public let operation: GitOperation?

    public init(
        space: String,
        absence: String? = nil,
        message: String? = nil,
        head: String? = nil,
        branch: String? = nil,
        base: String? = nil,
        problem: String? = nil,
        uncommitted: ChangeList? = nil,
        commits: [BranchCommit]? = nil,
        moreCommits: Int? = nil,
        branchFiles: ChangeList? = nil,
        operation: GitOperation? = nil,
    ) {
        self.space = space
        self.absence = absence
        self.message = message
        self.head = head
        self.branch = branch
        self.base = base
        self.problem = problem
        self.uncommitted = uncommitted
        self.commits = commits
        self.moreCommits = moreCommits
        self.branchFiles = branchFiles
        self.operation = operation
    }
}
