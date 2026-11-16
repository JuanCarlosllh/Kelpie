import Foundation
import KelpieCore

extension MainWindow {
    func showOrchestratorView(_ view: OrchestratorView) {
        model.orchestratorView = view
        sync()
        if view == .terminal { focusTerminal() }
    }

    /// The conversation covers the orchestrator's panes only while its space shows and the Control Panel is hidden.
    var coversOrchestrator: Bool {
        workspace.selected == .orchestrator && !controlPanel.isShown && model.orchestratorView == .conversation
    }

    /// Polls the transcript while the conversation shows, and parses it only when the file grew.
    func followConversation() {
        guard coversOrchestrator else {
            conversationTask?.cancel()
            conversationTask = nil
            return
        }
        guard conversationTask == nil else { return }
        conversationTask = Task { [weak self] in
            var known: (session: String, size: UInt64)?
            while !Task.isCancelled {
                guard let self else { return }
                known = await readConversation(after: known)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func readConversation(after known: (session: String, size: UInt64)?) async -> (session: String, size: UInt64)? {
        guard let orchestration, let session = orchestratorTerminals().lazy.compactMap({ self.agents.live[$0]?.agentSession }).first else {
            model.set(\.conversation, to: hasOrchestratorAgent() ? .loading : .notStarted)
            return nil
        }
        let size = known?.session == session ? known?.size : nil
        switch await orchestration.transcripts.conversation(of: session, after: size) {
        case let .read(items, size):
            model.set(\.conversation, to: .items(items))
            return (session, size)
        case .unchanged:
            return known
        case .missing:
            model.set(\.conversation, to: .unreadable)
            return nil
        }
    }
}
