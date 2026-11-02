import AppKit
import KelpieCore

extension MainWindow {
    /// Runs on every `sync()`. In a visible window, the section's space and every space with a diff tab are followed, and a space git is removing never is.
    func updateSourceControlPanel() {
        let space = workspace.selected
        var followed: [Space: String] = [:]
        if window.isVisible {
            let watched = allSpaces.filter(hasDiffs) + (model.shownInspectorSection == .sourceControl ? [space] : [])
            for other in watched where other != .scratchpad && !workspace.isDeleting(other) {
                followed[other] = workspace.startFolder(of: other, home: home)
            }
        }
        sourceControlTasks.follow(followed)
        let panel = SourceControlPanel.resolve(space, refresh: sourceControlTasks.refresh)
        if model.sourceControlPanel != panel { model.sourceControlPanel = panel }
    }

    /// An agent that just went idle or done has finished writing, even if the watcher merged its last events away.
    func refreshSourceControl(after before: AgentState?, of id: TerminalID) {
        guard let after = agents.live[id]?.state, after != before, after == .idle || after == .done, let space = workspace.space(of: id) else { return }
        sourceControlTasks.refresh(space)
    }
}
