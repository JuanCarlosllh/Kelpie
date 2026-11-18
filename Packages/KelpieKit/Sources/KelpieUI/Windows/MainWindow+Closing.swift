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

    /// Closing the orchestrator's terminal ends its conversation, so it asks as New Session does.
    func confirmClose(_ id: TabID) {
        guard workspace.space(of: id) != .orchestrator else { return confirmNewOrchestratorSession() }
        confirmEnding(.closeTerminal, ["terminal": String(id.rawValue)], ending: [id]) { found in
            CloseText.tab(title(of: id), found[0].risk)
        }
    }

    /// The menu item closes the others of the focused tab, and the command reports when there is none.
    func confirmCloseOthers(_ id: TabID?) {
        guard let id = id ?? workspace.focusedTerminal else { return run(.closeOtherTerminals) }
        confirmEnding(.closeOtherTerminals, ["terminal": String(id.rawValue)], ending: workspace.otherTabs(of: id)) { found in
            CloseText.otherTabs(found.map { (title(of: $0.id), $0.risk) })
        }
    }

    func confirmRemoval(of project: ProjectID) {
        var next = workspace
        let closing = (try? next.remove(project)) ?? []
        let name = workspace.project(project)?.name ?? "project"
        confirmEnding(.removeProject, ["project": String(project.rawValue)], ending: closing) { found in
            CloseText.project(name, found.map { (title(of: $0.id), $0.risk) })
        }
    }

    /// The conversation ends even when nothing runs, so this asks every time.
    func confirmNewOrchestratorSession() {
        let found = risks(of: orchestratorTerminals())
        let text = CloseText.orchestratorSession(found.map { (title(of: $0.id), $0.risk) })
        show()
        Task {
            guard await CloseAlert.confirm(text, in: window) else { return }
            run(.newOrchestratorSession, found.isEmpty ? [:] : ["force": "true"])
        }
    }

    /// Nothing runs, so the command goes at once. Otherwise it goes after the alert with force, and the alert never names a socket summary.
    private func confirmEnding(
        _ descriptor: CommandDescriptor,
        _ arguments: [String: String],
        ending ids: [TerminalID],
        text: ([(id: TerminalID, risk: CloseRisk)]) -> CloseText,
    ) {
        let found = risks(of: ids)
        guard !found.isEmpty else { return run(descriptor, arguments) }
        let shown = text(found)
        show()
        Task {
            guard await CloseAlert.confirm(shown, in: window) else { return }
            run(descriptor, arguments.merging(["force": "true"]) { $1 })
        }
    }

    private func title(of id: TabID) -> String {
        TabTitle.short(tabs.look(of: id)?.title ?? "Terminal")
    }
}
