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
            noteWorkerTurn(after, after: before, of: id)
            refreshSourceControl(after: before?.state, of: id)
            foregrounds.apply(update, to: id)
            if let before, let after, after.differsOnlyInDetail(from: before) { return syncControlPanel() }
            sync()
        }
    }

    func syncAgents() {
        model.agents = agentLines()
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
        guard let reply = agentIntegrations.first(where: { $0.kind == status.kind })?.reply(to: choices, option: request.option) else {
            throw .invalidArguments("option \(request.option) of terminal \(terminal) can only be answered in the terminal")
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
