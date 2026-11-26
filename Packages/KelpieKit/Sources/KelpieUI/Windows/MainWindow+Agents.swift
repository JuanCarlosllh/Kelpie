import KelpieCore

extension MainWindow {
    /// An update for a tab that closed, or whose session changed, is dropped.
    func watchSession(_ id: TerminalID) {
        guard let session = workspace.session(of: id) else { return }
        sessions.watch(session) { [weak self] update in
            guard let self, workspace.session(of: id) == session else { return }
            let before = agents.live[id]
            agents.apply(update, to: id)
            let after = agents.live[id]
            noteAgent(after, after: before, of: id)
            noteEdit(after, after: before, of: id)
            noteWorkerTurn(after, after: before, of: id)
            orchestration?.noteQuestion(session, of: id, after, after: before)
            orchestration?.noteAgent(session, of: id, update, after: before)
            refreshSourceControl(after: before?.state, of: id)
            foregrounds.apply(update, to: id)
            if let before, let after, after.differsOnlyInDetail(from: before) { return syncControlPanel() }
            scheduleSync(.agent)
        }
    }

    func syncAgents() {
        model.set(\.agents, to: agentLines())
        syncWorkerRows()
    }

    func agentLines() -> [Space: [AgentLine]] {
        allSpaces.reduce(into: [:]) { lines, space in
            let tabs = workspace.layout(of: space).terminals
            let titles = tabs.reduce(into: [TerminalID: String]()) { titles, id in titles[id] = terminals.status(of: id)?.title }
            let found = AgentLine.lines(of: tabs, titles: titles, agents: agents.live)
            if !found.isEmpty { lines[space] = found }
        }
    }

    /// Only an option the board shows can be sent, and the question never reaches the log.
    func answerAgent(_ request: AgentAnswerRequest) throws(CommandError) {
        let terminal = request.terminal.rawValue
        guard let status = agents.live[request.terminal], let session = workspace.session(of: request.terminal) else {
            throw .invalidArguments("terminal \(terminal) has no agent")
        }
        guard status.state == .waiting, let choices = status.detail.choices, choices.labels.indices.contains(request.option - 1) else {
            throw .invalidArguments("the agent of terminal \(terminal) is not waiting on a choice with option \(request.option)")
        }
        try answer(status, choices, option: request.option, session: session, of: request.terminal)
    }

    /// The Control Panel's answer path: the host types the keys only while the agent still waits on the wait the app saw.
    func answer(_ status: AgentStatus, _ choices: AgentChoices, option: Int, session: SessionID, of id: TerminalID) throws(CommandError) {
        guard let reply = agentIntegrations.first(where: { $0.kind == status.kind })?.reply(to: choices, option: option) else {
            throw .invalidArguments("option \(option) of terminal \(id.rawValue) can only be answered in the terminal")
        }
        sessions.answer(session, AgentAnswer(agentSession: status.agentSession, since: status.since, reply: reply))
    }

    func forgetSession(_ id: TerminalID) {
        if let session = workspace.session(of: id) { sessions.unwatch(session) }
        agents.forget(id)
        controlPanel.activity.forget(id)
        foregrounds.forget(id)
    }
}
