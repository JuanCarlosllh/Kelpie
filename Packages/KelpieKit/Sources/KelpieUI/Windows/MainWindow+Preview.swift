import Foundation
import KelpieCore

extension MainWindow {
    /// A worker's terminal stays in its worktree's space. The preview only shows it at the right edge of the orchestrator's space.
    func preview(_ request: PreviewRequest) throws {
        switch request {
        case .close:
            model.previewedWorker = nil
            model.previewsOrchestrator = false
        case .orchestrator:
            model.previewedWorker = nil
            model.previewsOrchestrator = true
        case let .worker(terminal, tab):
            let (worker, _) = try ownedWorker(terminal)
            model.previewedWorker = worker.session
            model.previewsOrchestrator = false
            model.previewTab = tab
        }
        sync()
    }

    /// Nil outside the orchestrator's space and under the Control Panel. Only a worker's Terminal tab places a surface.
    func previewGuest() -> TerminalStack.Guest? {
        guard workspace.selected == .orchestrator, !controlPanel.isShown, let shown = shownPreview() else {
            model.set(\.preview, to: nil)
            return nil
        }
        model.set(\.preview, to: shown)
        if case .orchestrator = shown { model.orchestratorActivitySeen = Date() }
        guard case let .worker(preview, .terminal) = shown else { return TerminalStack.Guest(surface: nil) }
        return TerminalStack.Guest(surface: tabs.views(of: [preview.terminal])[preview.terminal], prompt: preview.prompt)
    }

    func forgetGonePreview() {
        guard let session = model.previewedWorker, orchestration?.roster.worker(session) == nil else { return }
        model.previewedWorker = nil
    }

    /// Entries the user has not seen in the orchestrator's own activity, for the count on its pinned row, and the shown activity kept current.
    func syncOrchestratorActivity() {
        let entries = orchestration?.activity ?? []
        let seen = model.orchestratorActivitySeen
        model.set(\.unseenOrchestratorActivity, to: entries.count { entry in seen.map { entry.time > $0 } ?? true })
        if model.preview != nil, let shown = shownPreview() { model.set(\.preview, to: shown) }
    }

    private func shownPreview() -> ShownPreview? {
        if model.previewsOrchestrator { return .orchestrator(orchestration?.activity ?? []) }
        guard let session = model.previewedWorker, let worker = orchestration?.roster.worker(session),
              let snapshot = snapshot(of: worker) else { return nil }
        let preview = WorkerPreview(
            terminal: snapshot.terminal, worker: snapshot, activity: worker.activity ?? [], waitingOn: agents.live[snapshot.terminal]?.waitingOn,
            approval: worker.approval,
        )
        return .worker(preview, model.previewTab)
    }
}
