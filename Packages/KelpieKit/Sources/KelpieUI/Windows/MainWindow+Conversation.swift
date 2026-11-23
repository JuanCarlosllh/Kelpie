import AppKit
import KelpieCore

/// What conversations outside the orchestrator need from the app: the transcripts, how New Claude Code Conversation starts, and where images go.
public struct ConversationTools {
    let transcripts: any TranscriptReading
    let command: @MainActor () -> String
    let images: any ImageSaving

    public init(transcripts: any TranscriptReading, command: @escaping @MainActor () -> String, images: any ImageSaving) {
        self.transcripts = transcripts
        self.command = command
        self.images = images
    }
}

extension MainWindow {
    func showOrchestratorView(_ view: TabMode) {
        model.orchestratorView = view
        sync()
        if view == .terminal { focusTerminal() }
    }

    /// The conversation covers the orchestrator's panes only while its space shows and the Control Panel is hidden.
    var coversOrchestrator: Bool {
        workspace.selected == .orchestrator && !controlPanel.isShown && model.orchestratorView == .conversation
    }

    func shows(_ terminal: TerminalID) -> TabMode {
        if orchestratorTerminals().contains(terminal) { return model.orchestratorView }
        return tabModes.shows(terminal, agent: agents.live[terminal])
    }

    /// The selected tab of each pane in the selected space that shows its conversation. The orchestrator's space has its own cover.
    func paneConversations(in layout: PaneLayout) -> [TabID: ConversationSession] {
        guard workspace.selected != .orchestrator else { return [:] }
        var shown: [TabID: ConversationSession] = [:]
        for pane in layout.panes where tabModes.shows(pane.selected, agent: agents.live[pane.selected]) == .conversation {
            shown[pane.selected] = conversation(of: pane.selected)
        }
        return shown
    }

    /// The orchestrator's own conversation for its terminals, else the terminal's, made on first use.
    @discardableResult
    func conversation(of terminal: TerminalID) -> ConversationSession {
        if orchestratorTerminals().contains(terminal) { return model.orchestratorConversation }
        if let session = model.conversations[terminal] { return session }
        let session = ConversationSession(owner: .terminal(terminal))
        session.follow(agents.live[terminal], terminal: terminal)
        model.conversations[terminal] = session
        return session
    }

    private var previewedConversation: TerminalID? {
        guard workspace.selected == .orchestrator, model.previewTab == .conversation else { return nil }
        return model.preview?.terminal
    }

    private func shownConversations() -> [ConversationSession] {
        guard !controlPanel.isShown else { return [] }
        var shown = coversOrchestrator ? [model.orchestratorConversation] : []
        shown += paneConversations(in: workspace.layout(of: workspace.selected)).sorted { $0.key < $1.key }.map(\.value)
        if let previewedConversation { shown.append(conversation(of: previewedConversation)) }
        return shown
    }

    /// Every terminal's conversation follows its agent's status, and one whose terminal is gone goes with it.
    func syncConversations() {
        for (terminal, session) in model.conversations {
            guard workspace.space(of: terminal) != nil else {
                model.conversations[terminal] = nil
                continue
            }
            session.follow(agents.live[terminal], terminal: terminal)
        }
        if let previewedConversation { conversation(of: previewedConversation) }
        followConversations()
    }

    /// Polls the transcripts of the conversations on screen, and parses one only when its files grew.
    func followConversations() {
        guard !shownConversations().isEmpty else {
            conversationTask?.cancel()
            conversationTask = nil
            return
        }
        guard conversationTask == nil else { return }
        conversationTask = Task { [weak self] in
            var known: [ObjectIdentifier: (session: String, size: UInt64)] = [:]
            while !Task.isCancelled {
                guard let self else { return }
                var next: [ObjectIdentifier: (session: String, size: UInt64)] = [:]
                for conversation in shownConversations() {
                    let id = ObjectIdentifier(conversation)
                    next[id] = await read(conversation, after: known[id])
                }
                known = next
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func agentTerminal(of conversation: ConversationSession) -> TerminalID? {
        guard conversation.isOrchestrator else { return conversation.terminal }
        return orchestratorTerminals().first { agents.live[$0] != nil }
    }

    private func read(_ conversation: ConversationSession, after known: (session: String, size: UInt64)?) async -> (session: String, size: UInt64)? {
        guard let transcripts = conversationTools?.transcripts ?? orchestration?.transcripts,
              let terminal = agentTerminal(of: conversation), let status = agents.live[terminal], TabModes.hasConversation(status)
        else {
            conversation.set(\.state, to: conversation.isOrchestrator && hasOrchestratorAgent() ? .loading : .notStarted)
            conversation.set(\.context, to: nil)
            return nil
        }
        let session = status.agentSession
        let size = known?.session == session ? known?.size : nil
        if size == nil { conversation.set(\.context, to: nil) }
        switch await transcripts.conversation(of: session, after: size, hidingKelpie: conversation.isOrchestrator) {
        case let .read(items, size, context):
            var outbox = conversation.outbox
            outbox.confirm(by: items, in: session)
            conversation.set(\.outbox, to: outbox)
            conversation.set(\.state, to: .items(items))
            conversation.set(\.context, to: context?.launched(with: status.options ?? []))
            return (session, size)
        case .unchanged:
            return known
        case .missing:
            // Claude Code writes the transcript with the first message, so a session the user has not written to yet is empty, not unreadable.
            conversation.set(\.state, to: conversation.outbox.messages.isEmpty ? .items([]) : .unreadable)
            conversation.set(\.context, to: nil)
            return nil
        }
    }
}

extension MainWindow {
    /// The host pastes the text and presses Return a moment later, as for a worker, also while a turn runs, where Claude Code queues it.
    func sendToConversation(_ text: String, in terminal: TerminalID) throws {
        let (status, session) = try claudeCode(in: terminal)
        try sessions.steer(session, AgentSteer.type(text, to: status, named: agentName(of: terminal)))
        conversation(of: terminal).outbox.send(text, queued: status.state == .running, session: status.agentSession)
    }

    func compactConversation(in terminal: TerminalID, focus: String) throws {
        let (status, session) = try claudeCode(in: terminal)
        let steer = try AgentSteer.compact(focus: focus, to: status, named: agentName(of: terminal))
        try sessions.steer(session, steer)
        if case let .type(text) = steer.action { conversation(of: terminal).outbox.send(text, queued: false, session: status.agentSession) }
    }

    func interruptConversation(in terminal: TerminalID) throws {
        let (status, session) = try claudeCode(in: terminal)
        guard let steer = AgentSteer.interrupt(status) else { return }
        sessions.steer(session, steer)
    }

    func sendToOrchestrator(_ text: String) throws {
        try sendToConversation(text, in: orchestratorAgent())
        Log.orchestrator.info("sent the user's message to the orchestrator")
    }

    func compactOrchestrator(focus: String) throws {
        try compactConversation(in: orchestratorAgent(), focus: focus)
        Log.orchestrator.info("asked the orchestrator to compact")
    }

    func interruptOrchestrator() throws {
        try interruptConversation(in: orchestratorAgent())
    }

    /// The orchestrator keeps its images in its own folder. Other conversations use Kelpie's images folder, which new conversations may read.
    func saveImages(_ images: [DraftImage], for conversation: ConversationSession) throws(CommandError) -> [String] {
        guard !images.isEmpty else { return [] }
        if conversation.isOrchestrator { return try saveOrchestratorImages(images) }
        guard let conversationTools else { throw .invalidArguments("Kelpie has no folder for images") }
        do {
            return try images.map { try conversationTools.images.save($0.data, fileExtension: $0.fileExtension) }
        } catch {
            throw .invalidArguments("the image could not be saved, \(error.localizedDescription)")
        }
    }

    func saveOrchestratorImages(_ images: [DraftImage]) throws(CommandError) -> [String] {
        guard let orchestration else { throw .invalidArguments("the orchestrator has not started") }
        do {
            return try images.map { image throws(OrchestratorError) in try orchestration.folder.saveImage(image.data, fileExtension: image.fileExtension) }
        } catch {
            throw .invalidArguments("the image could not be saved, \(error.description)")
        }
    }

    private func orchestratorAgent() throws(CommandError) -> TerminalID {
        guard let terminal = orchestratorTerminals().first(where: { agents.live[$0] != nil }) else {
            throw .invalidArguments("the orchestrator has not started")
        }
        return terminal
    }

    private func agentName(of terminal: TerminalID) -> String {
        orchestratorTerminals().contains(terminal) ? "the orchestrator" : "Claude Code in terminal \(terminal.rawValue)"
    }

    private func claudeCode(in terminal: TerminalID) throws(CommandError) -> (AgentStatus, SessionID) {
        guard workspace.space(of: terminal) != nil else { throw .invalidArguments("no terminal \(terminal.rawValue)") }
        guard let status = agents.live[terminal], TabModes.hasConversation(status), let session = workspace.session(of: terminal) else {
            throw notRunning(in: terminal)
        }
        return (status, session)
    }

    private func notRunning(in terminal: TerminalID) -> CommandError {
        if orchestratorTerminals().contains(terminal) { return .invalidArguments("the orchestrator has not started") }
        return .invalidArguments("Claude Code is not running in terminal \(terminal.rawValue)")
    }
}

extension MainWindow {
    public func useConversations(_ tools: ConversationTools) {
        conversationTools = tools
    }

    /// The orchestrator's terminals flip the whole space. Any other tab shows its conversation only while Claude Code runs there.
    func show(_ mode: TabMode, of terminal: TerminalID) throws(CommandError) {
        guard workspace.space(of: terminal) != nil else { throw .invalidArguments("no terminal \(terminal.rawValue)") }
        if orchestratorTerminals().contains(terminal) { return showOrchestratorView(mode) }
        if mode == .conversation, !TabModes.hasConversation(agents.live[terminal]) {
            throw notRunning(in: terminal)
        }
        tabModes.choose(mode, for: terminal)
        sync()
        if mode == .terminal, workspace.focusedTerminal == terminal { focusTerminal() }
    }

    /// The View menu's keys act on the focused tab, and on the orchestrator in its own space.
    func showFocusedTab(_ mode: TabMode) {
        if workspace.selected == .orchestrator { return run(.showOrchestratorView, ["view": mode.rawValue]) }
        guard let terminal = workspace.focusedTerminal, TabModes.hasConversation(agents.live[terminal]) else { return NSSound.beep() }
        run(.showTabMode, ["terminal": String(terminal.rawValue), "view": mode.rawValue])
    }

    /// Plain `claude` in the space's folder, then the login shell, shown as its conversation from the start.
    func newConversation(in pane: PaneID?) async throws -> TerminalID {
        let space = try pane.map { pane throws(CommandError) in
            guard let space = workspace.space(of: pane) else { throw .invalidArguments("no pane \(pane.rawValue)") }
            return space
        } ?? workspace.selected
        guard space != .orchestrator else { throw CommandError.invalidArguments("the orchestrator's space starts no Claude Code conversation") }
        guard let conversationTools else { throw CommandError.invalidArguments("Kelpie cannot start Claude Code here") }
        let launch = try TerminalLaunch.resuming(conversationTools.command(), in: startFolder(for: pane))
        let id = if let pane { try await open(launch, in: pane) } else { try await open(launch) }
        tabModes.choose(.conversation, for: id)
        sync()
        return id
    }
}
