import KelpieCore

extension MainWindow {
    /// An update for a tab that closed, or whose session changed, is dropped.
    func watchSession(_ id: TerminalID) {
        guard let session = workspace.session(of: id) else { return }
        sessions.watch(session) { [weak self] update in
            guard let self, workspace.session(of: id) == session else { return }
            let before = agents.live[id]
            agents.apply(update, to: id)
            let after = agents.live[id]
            noteAgent(after, after: before, of: id)
            refreshSourceControl(after: before?.state, of: id)
            foregrounds.apply(update, to: id)
            if let before, let after, after.differsOnlyInDetail(from: before) { return syncControlPanel() }
            sync()
        }
    }

    func agentLines() -> [Space: [AgentLine]] {
        allSpaces.reduce(into: [:]) { lines, space in
            let tabs = workspace.layout(of: space).terminals
            let titles = tabs.reduce(into: [TerminalID: String]()) { titles, id in titles[id] = terminals.status(of: id)?.title }
            let found = AgentLine.lines(of: tabs, titles: titles, agents: agents.live)
            if !found.isEmpty { lines[space] = found }
        }
    }

    func forgetSession(_ id: TerminalID) {
        if let session = workspace.session(of: id) { sessions.unwatch(session) }
        agents.forget(id)
        controlPanel.activity.forget(id)
        foregrounds.forget(id)
    }
}
