import KelpieCore

extension MainWindow {
    /// An update for a tab that closed, or whose session changed, is dropped.
    func watchAgent(_ id: TerminalID) {
        guard let session = workspace.session(of: id) else { return }
        sessions.watchAgent(of: session) { [weak self] status in
            guard let self, workspace.session(of: id) == session else { return }
            agents[id] = status
            sync()
        }
    }

    func forgetAgent(_ id: TerminalID) {
        if let session = workspace.session(of: id) { sessions.unwatchAgent(of: session) }
        agents[id] = nil
    }
}
