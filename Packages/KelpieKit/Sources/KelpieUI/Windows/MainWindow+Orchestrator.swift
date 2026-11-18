import AppKit
import KelpieCore

public extension MainWindow {
    /// Set before `restore()`, so the orchestrator's tabs restart in its folder and its workers are known.
    func useOrchestrator(
        _ orchestrator: any OrchestratorPreparing, workers: any WorkerStoring, transcripts: any TranscriptReading, events: WorkerEvents,
        repositories: any RepositoryCloning,
    ) {
        let orchestration = Orchestration(folder: orchestrator, store: workers, transcripts: transcripts, events: events, repositories: repositories)
        orchestration.onChange = { [weak self] in self?.syncWorkerRows() }
        self.orchestration = orchestration
        orchestration.noteOrchestrator(.launched(at: Date()))
        model.orchestratorActivitySeen = Date()
        workspace.orchestratorFolder = orchestrator.folder
        // A resumed orchestrator loads the workflows plugin from its saved flags, without a new prepare.
        _ = try? orchestrator.prepareWorkflows()
    }

    func workflows() throws -> [Workflow] {
        guard let orchestration else { throw WorkerError.noOrchestrator }
        return try orchestration.folder.workflows()
    }

    func showWorkflowsFolder() throws {
        guard let orchestration else { throw WorkerError.noOrchestrator }
        let folder = try orchestration.folder.prepareWorkflows()
        NSWorkspace.shared.open(URL(fileURLWithPath: folder, isDirectory: true))
    }

    /// Opening the orchestrator starts it the first time, and later shows the same session.
    func open(_ space: Space) async throws {
        try await select(space)
        if space == .orchestrator { try await startOrchestrator() }
    }

    /// The workers belong to the orchestrator role, so the fresh conversation finds them with `worker.list`.
    func newOrchestratorSession(force: Bool) async throws {
        guard orchestration != nil else { throw WorkerError.noOrchestrator }
        let running = orchestratorTerminals()
        try requireSafeToEnd(running, force: force)
        for id in running {
            end(id)
        }
        try await select(.orchestrator)
        try await startOrchestrator()
    }
}

extension MainWindow {
    /// A space whose tabs are only documents has no orchestrator either.
    func startOrchestrator() async throws {
        guard let orchestration, orchestratorTerminals().isEmpty else { return }
        let launch = try orchestration.folder.prepare()
        _ = try await start(launch, in: .orchestrator, pane: nil, orchestrator: true) { id in workspace.attachOrchestrator(id) }
    }

    func orchestratorTerminals() -> [TerminalID] {
        workspace.terminals(in: .orchestrator).filter { workspace.session(of: $0) != nil }
    }

    /// Every terminal of the orchestrator's space reaches its socket, also a plain shell and a tab restored after a reboot.
    func reachingOrchestrator(_ launch: TerminalLaunch, in space: Space) -> TerminalLaunch {
        guard space == .orchestrator, let orchestration else { return launch }
        return launch.reaching(orchestration.folder.access)
    }

    func orchestratorSnapshot() -> OrchestratorSnapshot? {
        orchestration.map { orchestration in
            OrchestratorSnapshot(
                isSelected: workspace.selected == .orchestrator,
                folder: orchestration.folder.folder,
                socket: orchestration.folder.socket,
                terminals: orchestratorTerminals(),
                workers: workerSnapshots(),
                pendingApprovals: pendingApprovals,
            )
        }.map { snapshot in
            var snapshot = snapshot
            snapshot.preview = model.preview?.terminal
            snapshot.previewTab = model.preview?.terminal == nil ? nil : model.previewTab.rawValue
            snapshot.previewsOrchestrator = model.previewsOrchestrator ? true : nil
            snapshot.view = model.orchestratorView.rawValue
            return snapshot
        }
    }
}
