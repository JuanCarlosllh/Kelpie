import KelpieCore

extension MainWindow {
    /// A live Claude Code in the orchestrator's terminals, which can take a workflow over.
    func hasOrchestratorAgent() -> Bool {
        orchestratorTerminals().contains { agents.live[$0] != nil }
    }

    /// `worker.start` already saved the worker, so the orchestrator finds it when the event wakes it.
    func handOver(_ worker: WorkerSnapshot, _ handover: WorkerHandover) {
        orchestration?.events.raise(handover.event(for: worker.terminal))
        Log.orchestrator.info("handed the worker in terminal \(worker.terminal.rawValue, privacy: .public) to the orchestrator")
    }

    func showWorkerForm() async throws {
        try await open(.orchestrator)
        model.isWorkerFormShown = true
    }
}

extension WorkspaceModel {
    func showWorkerForm() {
        run(.showWorkerForm)
    }

    func workflowsForForm() -> [Workflow] {
        (try? window?.workflows()) ?? []
    }

    func handOverWorker(_ arguments: [String: String]) async throws {
        _ = try await window?.registry.run(CommandDescriptor.handOverWorker.id, arguments: arguments)
    }
}
