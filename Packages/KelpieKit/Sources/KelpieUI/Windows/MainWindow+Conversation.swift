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
            model.set(\.orchestratorContext, to: nil)
            return nil
        }
        let size = known?.session == session ? known?.size : nil
        if size == nil { model.set(\.orchestratorContext, to: nil) }
        switch await orchestration.transcripts.conversation(of: session, after: size) {
        case let .read(items, size, context):
            var outbox = model.outbox
            outbox.confirm(by: items, in: session)
            model.set(\.outbox, to: outbox)
            model.set(\.conversation, to: .items(items))
            let options = orchestratorTerminals().lazy.compactMap { self.agents.live[$0]?.options }.first ?? []
            model.set(\.orchestratorContext, to: context?.launched(with: options))
            return (session, size)
        case .unchanged:
            return known
        case .missing:
            model.set(\.conversation, to: .unreadable)
            model.set(\.orchestratorContext, to: nil)
            return nil
        }
    }
}

extension MainWindow {
    /// The host pastes the text and presses Return a moment later, as for a worker, also while a turn runs, where Claude Code queues it.
    func sendToOrchestrator(_ text: String) throws {
        let (terminal, session) = try orchestratorAgent()
        let status = agents.live[terminal]
        try sessions.steer(session, AgentSteer.type(text, to: status))
        model.outbox.send(text, queued: status?.state == .running, session: status?.agentSession ?? "")
        Log.orchestrator.info("sent the user's message to the orchestrator")
    }

    func saveOrchestratorImages(_ images: [DraftImage]) throws(CommandError) -> [String] {
        guard let orchestration else { throw .invalidArguments("the orchestrator has not started") }
        do {
            return try images.map { image throws(OrchestratorError) in try orchestration.folder.saveImage(image.data, fileExtension: image.fileExtension) }
        } catch {
            throw .invalidArguments("the image could not be saved, \(error.description)")
        }
    }

    func compactOrchestrator(focus: String) throws {
        let (terminal, session) = try orchestratorAgent()
        let status = agents.live[terminal]
        let steer = try AgentSteer.compact(focus: focus, to: status)
        try sessions.steer(session, steer)
        if case let .type(text) = steer.action { model.outbox.send(text, queued: false, session: status?.agentSession ?? "") }
        Log.orchestrator.info("asked the orchestrator to compact")
    }

    func interruptOrchestrator() throws {
        let (terminal, session) = try orchestratorAgent()
        guard let steer = AgentSteer.interrupt(agents.live[terminal]) else { return }
        sessions.steer(session, steer)
    }

    private func orchestratorAgent() throws(CommandError) -> (TerminalID, SessionID) {
        guard let terminal = orchestratorTerminals().first(where: { agents.live[$0] != nil }), let session = workspace.session(of: terminal) else {
            throw .invalidArguments("the orchestrator has not started")
        }
        return (terminal, session)
    }
}
