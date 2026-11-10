import Foundation
import KelpieCore

enum JiraIssueLink {
    /// The link names the key the branch asked for, so a moved issue opens through Jira's own redirect.
    static func url(
        of space: Space?,
        in workspace: Workspace,
        issue: (JiraIssueKey) -> JiraIssue?,
        browseURL: (JiraIssue) -> URL?,
    ) throws(CommandError) -> URL {
        let space = space ?? workspace.selected
        if space == .scratchpad { throw .invalidArguments("the Scratchpad has no Jira issue") }
        if space == .orchestrator { throw .invalidArguments("the Orchestrator has no Jira issue") }
        let candidates = workspace.worktree(of: space)?.branch.map(JiraIssueKey.candidates(in:)) ?? []
        guard let requested = candidates.first(where: { issue($0) != nil }), let found = issue(requested) else {
            throw .invalidArguments("this space has no Jira issue")
        }
        guard let url = browseURL(found.keyed(requested)) else { throw .invalidArguments("set the Jira site in Settings > Jira") }
        return url
    }
}

private extension JiraIssue {
    func keyed(_ requested: JiraIssueKey) -> JiraIssue {
        JiraIssue(key: requested, summary: summary, typeName: typeName, typeIcon: typeIcon, status: status, category: category)
    }
}
