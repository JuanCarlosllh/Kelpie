import AppKit
import KelpieCore

extension MainWindow {
    /// Runs on every `sync()`. The selected space is followed while its section shows in a visible window, and a space git is removing never is.
    func updateSourceControlPanel() {
        let space = workspace.selected
        var followed: [Space: String] = [:]
        if model.shownInspectorSection == .sourceControl, window.isVisible, space != .scratchpad, !workspace.isDeleting(space) {
            followed[space] = workspace.startFolder(of: space, home: home)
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
