import KelpieCore

extension MainWindow {
    func risks(of ids: [TerminalID]) -> [(id: TerminalID, risk: CloseRisk)] {
        ids.compactMap { id in CloseRisk.of(id, agents: agents, foregrounds: foregrounds).map { (id, $0) } }
    }

    /// The command checks again after any alert, so a program that started since then still needs force.
    func requireSafeToEnd(_ ids: [TerminalID], force: Bool) throws(TerminalError) {
        let found = risks(of: ids)
        guard force || found.isEmpty else { throw .running(CloseRisk.summary(found)) }
    }
}
