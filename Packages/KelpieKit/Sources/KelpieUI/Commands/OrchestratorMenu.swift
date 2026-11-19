import AppKit
import KelpieCore
import SwiftUI

/// The orchestrator's actions, so none lives only in its header or a worker's box. Grant, Refuse and Nudge act on the previewed worker.
/// Items with a key stay enabled and beep when they do not apply, because a disabled SwiftUI item keeps its key dead.
/// Interrupt acts only in the orchestrator's space, so Command-period in a worker's terminal never stops the orchestrator.
struct OrchestratorMenu: Commands {
    let model: WorkspaceModel
    let window: @MainActor () -> MainWindow

    var body: some Commands {
        CommandMenu("Orchestrator") {
            Button(CommandDescriptor.showWorkerForm.title) { window().run(.showWorkerForm) }
                .keyboardShortcut("n", modifiers: [.command, .option])
            Button(CommandDescriptor.newOrchestratorSession.title) { window().confirmNewOrchestratorSession() }
            Divider()
            Button("Show Conversation") { window().run(.showOrchestratorView, ["view": OrchestratorView.conversation.rawValue]) }
                .keyboardShortcut("1", modifiers: [.command, .option])
            Button("Show Terminal") { window().run(.showOrchestratorView, ["view": OrchestratorView.terminal.rawValue]) }
                .keyboardShortcut("2", modifiers: [.command, .option])
            Button(CommandDescriptor.interruptOrchestrator.title) {
                let state = model.orchestratorAgent
                guard model.selected == .orchestrator, state == .running || state == .waiting else { return NSSound.beep() }
                window().run(.interruptOrchestrator)
            }
            .keyboardShortcut(".")
            Button(CommandDescriptor.compactOrchestrator.title) { window().run(.compactOrchestrator) }
                .disabled(model.orchestratorAgent != .idle && model.orchestratorAgent != .done)
            Divider()
            Button(CommandDescriptor.grantApproval.title) { decide(granted: true) }
                .disabled(previewed?.approval == nil)
            Button(CommandDescriptor.refuseApproval.title) { decide(granted: false) }
                .disabled(previewed?.approval == nil)
            Button("Nudge Orchestrator") { nudge() }
                .disabled(previewed?.stalled == nil || !model.isOrchestratorRunning)
        }
    }

    private var previewed: WorkerRow? {
        guard let terminal = model.preview?.terminal else { return nil }
        return model.workerRows.first { $0.id == terminal }
    }

    private func decide(granted: Bool) {
        guard let row = previewed else { return }
        model.decideApproval(of: row.id, granted: granted, note: "")
    }

    private func nudge() {
        guard let row = previewed, let ended = row.since else { return }
        let issue = model.jiraIssue(of: .worktree(row.worker.worktree)).map { WorkerTitle.Issue(key: $0.issue.key.rawValue, summary: $0.issue.summary) }
        model.nudgeOrchestrator(about: row.id, worker: WorkerTitle(branch: row.worker.branch, issue: issue).lead, ended: ended)
    }
}
