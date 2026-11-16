import AppKit
import KelpieCore

extension MainWindow {
    /// Runs on every `sync()`. In a visible window, the section's space and every space with a diff tab are followed, and a space git is removing never is.
    func updateSourceControlPanel() {
        let space = workspace.selected
        var followed: [Space: String] = [:]
        if window.isVisible {
            let watched = allSpaces.filter(hasDiffs) + (model.shownInspectorSection == .sourceControl ? [space] : [])
            for other in watched where ![.scratchpad, .orchestrator].contains(other) && !workspace.isDeleting(other) {
                followed[other] = workspace.startFolder(of: other, home: home)
            }
        }
        sourceControlTasks.follow(followed)
        toolbar.showBranchReview(
            isEnabled: workspace.reviewRoot(of: space) != nil && !workspace.isDeleting(space),
            isShown: workspace.shownReview(.branch, in: space) != nil,
        )
        let panel = SourceControlPanel.resolve(space, refresh: sourceControlTasks.refresh)
        if model.sourceControlPanel != panel { model.sourceControlPanel = panel }
    }

    /// An agent that just went idle or done has finished writing, even if the watcher merged its last events away.
    func refreshSourceControl(after before: AgentState?, of id: TerminalID) {
        guard let after = agents.live[id]?.state, after != before, after == .idle || after == .done, let space = workspace.space(of: id) else { return }
        sourceControlTasks.refresh(space)
    }

    /// A row opens through `diff.open`, as the socket does, so there is one path for the action.
    func openDiff(_ file: SourceControlContent.File, preview: Bool) {
        guard let root = workspace.reviewRoot(of: workspace.selected) else { return }
        var arguments = ["path": (root as NSString).appendingPathComponent(file.change.path), "scope": file.scope.name, "preview": String(preview)]
        if case let .commit(hash) = file.scope { arguments["commit"] = hash }
        run(.openDiff, arguments)
    }

    /// Opens a whole scope's review at its top, through `diff.open` with the root as the path.
    func openReview(_ scope: DiffScope, preview: Bool = false) {
        guard let root = workspace.reviewRoot(of: workspace.selected) else { return }
        var arguments = ["path": root, "scope": scope.name, "preview": String(preview)]
        if case let .commit(hash) = scope { arguments["commit"] = hash }
        run(.openDiff, arguments)
    }

    /// A review hidden behind another tab comes forward instead of closing.
    func toggleBranchReview() {
        if let shown = workspace.shownReview(.branch, in: workspace.selected) {
            run(.closeTerminal, ["terminal": String(shown.rawValue)])
        } else {
            openReview(.branch)
        }
    }

    func openChangedFile(_ file: SourceControlContent.File) {
        guard let root = workspace.reviewRoot(of: workspace.selected) else { return }
        run(.openFile, ["path": (root as NSString).appendingPathComponent(file.change.path)])
    }
}
