/// A task may open several pull requests, each from its own branch that starts with the same issue key, such as `ACME-7/fix` and `ACME-7/revert`.
public enum IssuePullRequests {
    private static let separators: Set<Character> = ["/", "-", "_", "."]

    /// The issue key that starts the branch with the separator after it, or nil when no key starts it.
    /// The prefix rides in a GitHub search, so only separators that the search syntax reads as text are kept.
    public static func prefix(of branch: String) -> String? {
        guard let key = JiraIssueKey.candidates(in: branch).first?.rawValue, branch.hasPrefix(key) else { return nil }
        guard let separator = branch.dropFirst(key.count).first else { return key + "/" }
        return separators.contains(separator) ? key + String(separator) : nil
    }

    /// The branch's own pull request and those of the branches that share its prefix, by number.
    public static func of(branch: String, in pullRequests: [String: PullRequest]) -> [PullRequest] {
        let prefix = prefix(of: branch)
        let members = pullRequests.filter { head, _ in head == branch || prefix.map(head.hasPrefix) == true }.values
        var seen = Set<String>()
        return members.sorted { $0.number < $1.number }.filter { seen.insert($0.id).inserted }
    }

    /// How many pull requests are in each status, in the order of `PullRequestStatus`.
    public static func tally(_ pullRequests: [PullRequest]) -> [StatusCount] {
        let counts = Dictionary(grouping: pullRequests, by: \.status).mapValues(\.count)
        return PullRequestStatus.allCases.compactMap { status in counts[status].map { StatusCount(status: status, count: $0) } }
    }
}

public struct StatusCount: Equatable, Sendable {
    public let status: PullRequestStatus
    public let count: Int

    public init(status: PullRequestStatus, count: Int) {
        self.status = status
        self.count = count
    }
}
