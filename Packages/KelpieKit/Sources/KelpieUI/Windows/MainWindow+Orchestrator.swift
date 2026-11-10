import KelpieCore

public extension MainWindow {
    /// Set before `restore()`, so the orchestrator's tabs restart in its folder.
    func useOrchestrator(_ orchestrator: any OrchestratorPreparing) {
        self.orchestrator = orchestrator
        workspace.orchestratorFolder = orchestrator.folder
    }

    /// Opening the orchestrator starts it the first time, and later shows the same session.
    func open(_ space: Space) async throws {
        try await select(space)
        if space == .orchestrator { try await startOrchestrator() }
    }
}

extension MainWindow {
    /// A space whose tabs are only documents has no orchestrator either.
    func startOrchestrator() async throws {
        guard let orchestrator, !workspace.terminals(in: .orchestrator).contains(where: { workspace.session(of: $0) != nil }) else { return }
        let launch = try orchestrator.prepare()
        _ = try await start(launch, in: .orchestrator, pane: nil) { id in workspace.attach(id, to: .orchestrator) }
    }

    func orchestratorSnapshot() -> OrchestratorSnapshot? {
        orchestrator.map { orchestrator in
            OrchestratorSnapshot(
                isSelected: workspace.selected == .orchestrator,
                folder: orchestrator.folder,
                socket: orchestrator.socket,
                terminals: workspace.terminals(in: .orchestrator).filter { workspace.session(of: $0) != nil },
            )
        }
    }
}
