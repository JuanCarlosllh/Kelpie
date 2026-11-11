import KelpieCore

/// What the Control Panel shows: the window owns it and hands the model a copy on each sync.
struct ControlPanelBoard: Equatable {
    var isShown = false
    var filter = BoardFilter()
    var lanes = BoardLanes.none
    var activity = ToolActivity()
    var cards: [BoardCard] = []

    var shownLanes: [BoardLane] {
        AgentBoard.lanes(of: cards, filter: filter, by: lanes)
    }

    /// Projects with an agent, in sidebar order, so a hidden project keeps its toggle.
    var projects: [(id: ProjectID, name: String)] {
        var seen: Set<ProjectID> = []
        return cards.compactMap { card in
            guard let project = card.project, seen.insert(project).inserted else { return nil }
            return (project, card.projectName)
        }
    }
}

extension WorkspaceModel {
    func branch(of space: Space) -> String? {
        switch space {
        case .orchestrator, .scratchpad: nil
        case let .project(id): repositories[id]?.baseLabel
        case let .worktree(path): worktreeRow(path)?.detail
        }
    }

    func jiraIssue(of space: Space) -> JiraRowIssue? {
        switch space {
        case .orchestrator, .scratchpad: nil
        case let .project(id): repositories[id]?.baseJiraIssue
        case let .worktree(path): worktreeRow(path)?.jiraIssue
        }
    }

    var waitingAgents: Int {
        agents.values.joined().count { $0.state == .waiting }
    }

    /// Approvals that wait for the user, for the waiting badge.
    var pendingApprovals: Int {
        workerRows.count { $0.approval != nil }
    }

    func decideApproval(of terminal: TerminalID, granted: Bool, note: String) {
        run(granted ? .grantApproval : .refuseApproval, ["terminal": String(terminal.rawValue), "note": note])
    }

    private func worktreeRow(_ path: String) -> WorktreeRow? {
        repositories.values.lazy.flatMap(\.worktrees).first { $0.path == path }
    }
}
