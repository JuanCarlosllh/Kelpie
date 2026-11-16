import Foundation
import KelpieCore

extension MainWindow {
    /// The terminal stays in its worktree's space. The preview only shows it at the right edge of the orchestrator's space.
    func previewWorker(_ terminal: TerminalID?) throws {
        guard let terminal else {
            model.previewedWorker = nil
            return sync()
        }
        let (worker, _) = try ownedWorker(terminal)
        model.previewedWorker = worker.session
        sync()
    }

    /// Nil outside the orchestrator's space, under the Control Panel, and for a session that is no longer a worker.
    func previewGuest() -> TerminalStack.Guest? {
        guard workspace.selected == .orchestrator, !controlPanel.isShown, let preview = currentPreview() else {
            model.set(\.preview, to: nil)
            return nil
        }
        model.set(\.preview, to: preview)
        return TerminalStack.Guest(surface: tabs.views(of: [preview.terminal])[preview.terminal])
    }

    func forgetGonePreview() {
        guard let session = model.previewedWorker, orchestration?.roster.worker(session) == nil else { return }
        model.previewedWorker = nil
    }

    private func currentPreview() -> WorkerPreview? {
        guard let session = model.previewedWorker, let worker = orchestration?.roster.worker(session),
              let snapshot = snapshot(of: worker) else { return nil }
        return WorkerPreview(terminal: snapshot.terminal, worker: snapshot)
    }
}
