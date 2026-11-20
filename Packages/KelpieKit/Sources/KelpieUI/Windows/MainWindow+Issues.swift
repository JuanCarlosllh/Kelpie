import AppKit
import KelpieCore

extension MainWindow {
    func makeIssueTasks() -> IssueTasks {
        let tasks = IssueTasks(trackers: [jiraTasks])
        tasks.onChange = { [weak self] in self?.scheduleSync(.issues) }
        return tasks
    }

    /// Runs on every `sync()`. A tracker is asked only for a section somebody can see, which also keeps Keychain prompts away.
    func updateIssuePanel() {
        let panel = IssuePanel.resolve(workspace.selected, in: workspace, branchIssue: issueTasks.branchIssue, details: issueTasks.details)
        if model.issuePanel != panel { model.issuePanel = panel }
        let branches = workspace.projects.flatMap { project in
            (workspace.base(of: project.id).map { [$0] } ?? []) + ownedWorktrees(of: project.id)
        }.compactMap(\.branch)
        issueTasks.keep(only: Set(branches.compactMap { branch in
            guard case let .found(tracker, summary) = issueTasks.branchIssue(branch) else { return nil }
            return IssueReference(tracker: tracker, key: summary.key)
        }))
        let isSeen = model.shownInspectorSection == .issue && NSApp.isActive && window.isVisible
        issueTasks.schedule(isSeen ? panel.reference : nil)
    }

    /// Another space's panel resolves the same way the selected one does, without asking its tracker.
    func openIssue(of space: Space?, item: IssueItem) throws(CommandError) {
        let space = space ?? workspace.selected
        let panel = IssuePanel.resolve(space, in: workspace, branchIssue: issueTasks.branchIssue, details: issueTasks.details)
        try NSWorkspace.shared.open(IssueLink.url(item: item, panel: panel))
    }
}
