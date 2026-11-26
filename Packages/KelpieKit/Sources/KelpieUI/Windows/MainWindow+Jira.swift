import AppKit
import KelpieCore

extension MainWindow: JiraConfiguring {
    public func apply(_ account: JiraAccount) {
        guard jiraTasks.configure(account) else { return }
        Task { await refreshJiraIssues() }
    }

    public func tokenChanged() {
        jiraTasks.tokenChanged()
        Task { await refreshJiraIssues() }
    }

    /// Receives the description of the last Jira or Keychain failure, and nil once a request succeeds or the account changes.
    public var onJiraProblem: ((String?) -> Void)? {
        get { jiraTasks.onProblem }
        set { jiraTasks.onProblem = newValue }
    }

    /// A token read may show a Keychain prompt, which must never appear while the user is elsewhere.
    func refreshJiraIssues() async {
        guard NSApp.isActive, window.isVisible else { return }
        let checkouts = workspace.projects.flatMap { project in
            (workspace.base(of: project.id).map { [$0] } ?? []) + ownedWorktrees(of: project.id)
        }
        await jiraTasks.refresh(branches: checkouts.compactMap(\.branch), mentioned: jiraTasks.mentioned)
    }

    func mentionJiraKeys(_ keys: Set<JiraIssueKey>, from list: ObjectIdentifier) {
        guard jiraTasks.mention(keys, from: list) else { return }
        Task { await refreshJiraIssues() }
    }

    var conversationJira: ConversationJira {
        ConversationJira(site: jiraTasks.account?.site, issues: jiraTasks.issues.mapValues { issue in
            .init(summary: issue.summary, status: issue.status, category: issue.category, icon: jiraTasks.icon(for: issue))
        })
    }

    func jiraIssue(of worktree: Worktree) -> JiraIssueSnapshot? {
        guard let issue = worktree.branch.flatMap(jiraTasks.issue(forBranch:)) else { return nil }
        return JiraIssueSnapshot(issue, url: jiraTasks.browseURL(for: issue))
    }

    func jiraRowIssue(forBranch branch: String) -> JiraRowIssue? {
        guard let issue = jiraTasks.issue(forBranch: branch) else { return nil }
        return JiraRowIssue(issue: issue, icon: jiraTasks.icon(for: issue))
    }

    func worktreeName(of source: WorktreeRequest.Source) async throws(CommandError) -> WorktreeName {
        switch source {
        case let .name(name): return name
        case let .existing(branch): return try WorktreeName(existing: branch)
        case let .issue(text):
            let found = try await jiraTasks.branchName(for: text)
            if let note = found.note { Log.jira.info("worktree named by its key: \(note, privacy: .public)") }
            return try WorktreeName(found.branch)
        }
    }

    func lookUpWorktreeIssue(_ text: String) async -> Result<JiraIssueBranch, CommandError> {
        do throws(CommandError) {
            return try await .success(jiraTasks.branchName(for: text))
        } catch {
            return .failure(error)
        }
    }

    func openJiraIssue(of space: Space?) throws(CommandError) {
        let url = try JiraIssueLink.url(
            of: space,
            in: workspace,
            issue: { jiraTasks.issue(forBranch: $0.rawValue) },
            browseURL: jiraTasks.browseURL(for:),
        )
        NSWorkspace.shared.open(url)
    }
}
