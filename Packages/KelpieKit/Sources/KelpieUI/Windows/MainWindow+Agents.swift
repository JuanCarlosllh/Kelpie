import KelpieCore

extension MainWindow {
    /// An update for a tab that closed, or whose session changed, is dropped.
    func watchAgent(_ id: TerminalID) {
        guard let session = workspace.session(of: id) else { return }
        sessions.watchAgent(of: session) { [weak self] update in
            guard let self, workspace.session(of: id) == session else { return }
            let before = agents.live[id]?.state
            agents.apply(update, to: id)
            refreshSourceControl(after: before, of: id)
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

    func forgetAgent(_ id: TerminalID) {
        if let session = workspace.session(of: id) { sessions.unwatchAgent(of: session) }
        agents.forget(id)
    }
}
