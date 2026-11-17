import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarStopTests {
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")
    private let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
    private let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false), isMissing: false)

    private func model() -> WorkspaceModel {
        let model = WorkspaceModel()
        model.projects = [app]
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature])]
        return model
    }

    /// The Control Panel sits above the Orchestrator, so Up from the Orchestrator opens it and Down leaves it.
    @Test func theControlPanelIsTheFirstStop() {
        let model = model()
        let rows = SidebarRow.rows(for: model, collapsed: [])

        #expect(SidebarStop.moving(-1, from: .space(.orchestrator), in: rows, model: model) == .controlPanel)
        #expect(SidebarStop.moving(1, from: .controlPanel, in: rows, model: model) == .space(.orchestrator))
        #expect(SidebarStop.moving(-1, from: .controlPanel, in: rows, model: model) == nil)
        #expect(SidebarStop.moving(1, from: .space(.orchestrator), in: rows, model: model) == .space(.scratchpad))
        #expect(SidebarStop.moving(-1, from: .space(.scratchpad), in: rows, model: model) == .space(.orchestrator))
        #expect(SidebarStop.moving(1, from: .space(.scratchpad), in: rows, model: model) == .space(.project(app.id)))
        #expect(SidebarStop.moving(-1, from: .space(.project(app.id)), in: rows, model: model) == .space(.scratchpad))
    }

    @Test func theControlPanelRowCountsWaitingAgentsInEverySpace() {
        let model = model()
        let waiting = AgentStatus(kind: AgentKind(rawValue: "claude"), state: .waiting, since: .now, processID: 1, agentSession: "a")
        let running = AgentStatus(kind: AgentKind(rawValue: "claude"), state: .running, since: .now, processID: 2, agentSession: "b")
        model.agents = [
            .scratchpad: [AgentLine(terminal: TerminalID(rawValue: 1), title: "a", status: waiting)],
            .project(app.id): [
                AgentLine(terminal: TerminalID(rawValue: 2), title: "b", status: waiting),
                AgentLine(terminal: TerminalID(rawValue: 3), title: "c", status: running),
            ],
        ]

        #expect(model.waitingAgents == 2)
        #expect(model.branch(of: .project(app.id)) == "main")
        #expect(model.branch(of: .worktree(feature.path)) == "feature")
        #expect(model.branch(of: .scratchpad) == nil)
    }

    /// Typing selects the next row whose title starts with the letters, as in a source list, and comes round from the top.
    @Test func typingSelectsTheNextRowThatStartsWithTheLetters() {
        let model = model()
        let rows = SidebarRow.rows(for: model, collapsed: [])

        #expect(SidebarStop.typed("f", from: .orchestrator, in: rows) == .worktree(feature.path))
        #expect(SidebarStop.typed("S", from: .orchestrator, in: rows) == .scratchpad)
        #expect(SidebarStop.typed("o", from: .worktree(feature.path), in: rows) == .orchestrator)
        #expect(SidebarStop.typed("zz", from: .orchestrator, in: rows) == nil)
    }

    /// A second letter refines the match, so it may stay on the selected row.
    @Test func moreLettersCanKeepTheSelectedRow() {
        let model = model()
        let rows = SidebarRow.rows(for: model, collapsed: [])

        #expect(SidebarStop.typed("fe", from: .worktree(feature.path), in: rows) == .worktree(feature.path))
        #expect(SidebarStop.typed("f", from: .worktree(feature.path), in: rows) == .worktree(feature.path))
    }
}
