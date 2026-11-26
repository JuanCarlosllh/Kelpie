import AppKit
import KelpieCore

extension MainWindow {
    /// Asks for the branch of each project's base and worktrees. A detached checkout has no pull request.
    /// A worker's task may open more pull requests from other branches, so its issue prefix is searched too.
    func refreshPullRequests(of ids: [ProjectID]? = nil) async {
        let workers = orchestration?.roster.workers ?? []
        let requests = workspace.projects.filter { ids?.contains($0.id) ?? true }.map { project in
            let checkouts = (workspace.base(of: project.id).map { [$0] } ?? []) + ownedWorktrees(of: project.id)
            let own = workers.filter { $0.project == project.folder }.map { branch(of: $0) }
            let companions = workers.flatMap(projectCompanions(of:)).filter { $0.project.id == project.id }.map(\.branch)
            let prefixes = (own + companions).compactMap(IssuePullRequests.prefix(of:))
            return PullRequestRequest(project: project, branches: Set(checkouts.compactMap(\.branch)), headPrefixes: Set(prefixes))
        }
        await pullRequestTasks.refresh(requests)
    }

    /// Nobody sees the sidebar of a hidden window or an app in the background, and becoming key refreshes it.
    public func startPullRequestPolling() {
        pullRequestTasks.startPolling { [weak self] in
            guard let self, NSApp.isActive, window.isVisible else { return }
            await refreshPullRequests()
            await pullRequestTasks.links.refresh()
        }
    }

    /// Runs on every `sync()`. GitHub is asked only for a section somebody can see, and the poll keeps it current.
    func updatePullRequestPanel() {
        let panel = PullRequestPanel.resolve(
            workspace.selected,
            in: workspace,
            sidebar: pullRequestTasks.sidebar(of:),
            activities: pullRequestTasks.activities,
        )
        if model.pullRequestPanel != panel { model.pullRequestPanel = panel }
        let isSeen = model.shownInspectorSection == .pullRequest && NSApp.isActive && window.isVisible
        guard isSeen, case let .shown(pullRequest, _, _) = panel else { return pullRequestTasks.scheduleActivity(of: nil) }
        pullRequestTasks.scheduleActivity(of: pullRequest.id)
    }

    func togglePullRequestCard(of space: Space?) throws(CommandError) {
        try model.pullRequestCard.toggle(space ?? workspace.selected)
    }

    func openPullRequest(of space: Space?, number: Int? = nil, item: PullRequestItem) throws(CommandError) {
        let url = try PullRequestLink.url(
            of: space ?? workspace.selected,
            number: number,
            item: item,
            in: workspace,
            activities: pullRequestTasks.activities,
            pullRequests: pullRequestTasks.pullRequests(of:),
        )
        NSWorkspace.shared.open(url)
    }
}
