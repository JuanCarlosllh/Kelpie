public struct JiraIssueBranch: Equatable, Sendable {
    public let branch: String
    public let summary: String?
    public let note: String?

    public init(branch: String, summary: String?, note: String?) {
        self.branch = branch
        self.summary = summary
        self.note = note
    }
}
