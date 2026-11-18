import Foundation
import KelpieCore

extension MainWindow {
    func hasOrchestratorAgent() -> Bool {
        orchestratorTerminals().contains { agents.live[$0] != nil }
    }

    /// `worker.start` already saved the worker, so the orchestrator finds it when the event wakes it.
    func handOver(_ worker: WorkerSnapshot, _ handover: WorkerHandover) {
        let event = handover.event(for: worker.terminal)
        if let session = workspace.session(of: worker.terminal) {
            orchestration?.raise(event, for: session)
        } else {
            if let entry = ActivityEntry.event(event, lastMessage: nil, at: Date()) { orchestration?.noteOrchestrator(entry) }
            orchestration?.events.raise(event)
        }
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

    func modelsForForm() async -> [String] {
        await window?.claudeUsage.modelSuggestions() ?? ClaudeModels.aliases
    }

    func handOverWorker(_ arguments: [String: String]) async throws {
        _ = try await window?.registry.run(CommandDescriptor.handOverWorker.id, arguments: arguments)
    }
}
