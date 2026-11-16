import KelpieCore

public extension MainWindow {
    func startSessionTokens(_ reader: any SessionTokenReading) {
        sessionTokens.onChange = { [weak self] in self?.syncControlPanel() }
        sessionTokens.start(reader: reader) { [weak self] in
            guard let self, controlPanel.isShown, window.isVisible else { return nil }
            return Set(agents.live.values.map(\.agentSession))
        }
    }
}

extension MainWindow {
    /// The sidebar keeps the keys while Up and Down walk its rows, and any other way in gives them to the board.
    func showControlPanel() {
        controlPanel.isShown = true
        sessionTokens.readSoon()
        sync()
        show()
        if !model.sidebarHasFocus { model.controlPanelFocusRequested = true }
    }

    /// Returns whether the panel was shown, so the caller can give the terminal its focus back.
    @discardableResult
    func hideControlPanel() -> Bool {
        defer { controlPanel.isShown = false }
        return controlPanel.isShown
    }

    func filterControlPanel(_ request: ControlPanelFilterRequest) {
        controlPanel.filter = request.applied(to: controlPanel.filter)
        syncControlPanel()
    }

    func groupControlPanel(_ lanes: BoardLanes) {
        controlPanel.lanes = lanes
        syncControlPanel()
    }

    /// Tool starts every few seconds per agent touch only the board, and only while it shows.
    func syncControlPanel() {
        controlPanel.cards = controlPanel.isShown ? controlPanelCards() : []
        if model.controlPanel != controlPanel { model.controlPanel = controlPanel }
        guard controlPanel.isShown else { return }
        let waiting = agents.live.values.count { $0.state == .waiting }
        window.show(WindowTitle(title: CommandDescriptor.showControlPanel.title, subtitle: waiting > 0 ? "\(waiting) waiting" : ""))
    }

    func noteAgent(_ current: AgentStatus?, after previous: AgentStatus?, of id: TerminalID) {
        if let start = current?.detail.toolAt, start != previous?.detail.toolAt { controlPanel.activity.note(start, for: id) }
    }

    func controlPanelCards() -> [BoardCard] {
        allSpaces.flatMap { space in
            let project = workspace.project(of: space)
            let name = project.flatMap { workspace.project($0)?.name } ?? (space == .orchestrator ? "Orchestrator" : "Scratchpad")
            return workspace.layout(of: space).terminals.compactMap { id -> BoardCard? in
                guard let status = agents.live[id] else { return nil }
                let usage = sessionTokens.tokens[status.agentSession]
                return BoardCard(
                    terminal: id,
                    space: space,
                    project: project,
                    projectName: name,
                    title: TabTitle.short(AgentLine.withoutGlyph(terminals.status(of: id)?.title ?? "Terminal")),
                    branch: model.branch(of: space),
                    issue: model.jiraIssue(of: space)?.issue.key.rawValue,
                    state: status.boardState,
                    since: status.since,
                    detail: status.detail,
                    model: usage.map { ModelName.display($0.model) },
                    tokens: usage?.tokens,
                )
            }
        }
    }

    func controlPanelSnapshot() -> ControlPanelSnapshot {
        var board = controlPanel
        board.cards = controlPanelCards()
        return ControlPanelSnapshot(
            isShown: board.isShown, filter: board.filter, lanes: board.lanes, board: board.shownLanes, waiting: waitingItems().count,
        )
    }
}
