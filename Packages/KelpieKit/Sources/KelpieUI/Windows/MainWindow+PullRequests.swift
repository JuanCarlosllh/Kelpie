import AppKit
import KelpieCore

extension MainWindow {
    /// Asks for the branch of each project's base and worktrees. A detached checkout has no pull request.
    func refreshPullRequests(of ids: [ProjectID]? = nil) async {
        let requests = workspace.projects.filter { ids?.contains($0.id) ?? true }.map { project in
            let checkouts = (workspace.base(of: project.id).map { [$0] } ?? []) + ownedWorktrees(of: project.id)
            return PullRequestRequest(project: project, branches: Set(checkouts.compactMap(\.branch)))
        }
        await pullRequestTasks.refresh(requests)
    }

    /// Nobody sees the sidebar of a hidden window or an app in the background, and becoming key refreshes it.
    public func startPullRequestPolling() {
        pullRequestTasks.startPolling { [weak self] in
            guard let self, NSApp.isActive, window.isVisible else { return }
            await refreshPullRequests()
        }
    }

    func togglePullRequestCard(of space: Space?) throws(CommandError) {
        try model.pullRequestCard.toggle(space ?? workspace.selected)
    }

    func openPullRequest(of space: Space?, item: PullRequestItem) throws(CommandError) {
        let url = try PullRequestLink.url(
            of: space ?? workspace.selected,
            item: item,
            in: workspace,
            activities: pullRequestTasks.activities,
            pullRequests: pullRequestTasks.pullRequests(of:),
        )
        NSWorkspace.shared.open(url)
    }
}
