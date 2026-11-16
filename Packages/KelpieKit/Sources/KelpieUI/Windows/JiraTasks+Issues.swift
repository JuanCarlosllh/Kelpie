import AppKit
import KelpieCore

extension JiraTasks: IssueTracking {
    var id: String { "jira" }
    var name: String { "Jira" }

    func branchIssue(_ branch: String) -> BranchIssue {
        let keys = JiraIssueKey.candidates(in: branch)
        guard let first = keys.first else { return .none }
        if let issue = issue(forBranch: branch) { return .found(tracker: id, summary(of: issue)) }
        if account?.keychainAccount == nil || lacksToken {
            return .notConfigured(message: "Add the site, email and API token in Settings > Jira to see \(first).", settings: "jira")
        }
        if keys.allSatisfy(hasAsked) { return .none }
        if let problem { return .unavailable(problem) }
        return .looking
    }

    func details(of key: String) async throws(IssueError) -> IssueDetails {
        guard let key = JiraIssueKey(key) else { throw IssueError("\(key) is not a Jira issue key") }
        return try await readDetails(of: key)
    }

    func search(_ text: String) async throws(IssueError) -> [IssueSuggestion] {
        try await searchIssues(text).map { issue in
            IssueSuggestion(issue: summary(of: issue), branch: JiraBranchName.make(key: issue.key, summary: issue.summary))
        }
    }

    private func summary(of issue: JiraIssue) -> IssueSummary {
        IssueSummary(
            key: issue.key.rawValue,
            title: issue.summary,
            status: IssueStatus(name: issue.status, category: issue.category),
            typeName: issue.typeName,
            typeIcon: issue.typeIcon,
            url: browseURL(for: issue),
        )
    }
}
