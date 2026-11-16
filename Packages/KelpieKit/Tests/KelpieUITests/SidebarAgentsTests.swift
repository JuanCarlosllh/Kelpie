import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct SidebarAgentsTests {
    private let claude = AgentKind(rawValue: "claude")
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)
    private let three = TerminalID(rawValue: 3)
    private let app = Project(id: ProjectID(rawValue: 1), name: "app", folder: "/work/app")

    private func status(_ state: AgentState, kind: AgentKind? = nil) -> AgentStatus {
        AgentStatus(kind: kind ?? claude, state: state, since: Date(timeIntervalSince1970: 1000), processID: 10, agentSession: "s")
    }

    private func line(_ state: AgentState, _ id: TerminalID? = nil) -> AgentLine {
        AgentLine(terminal: id ?? one, title: "work", status: status(state))
    }

    @Test func linesFollowTabOrderAndSkipTerminalsWithoutAnAgent() {
        let lines = AgentLine.lines(
            of: [three, one, two],
            titles: [one: "/Users/x/work/app", two: "zsh", three: "Fix the login bug"],
            agents: [three: status(.running), one: status(.done)],
        )

        #expect(lines.map(\.id) == [three, one])
        #expect(lines.map(\.label) == ["Fix the login bug - Claude", "app - Claude"])
        #expect(lines.map(\.state) == [.running, .done])
    }

    /// The line already shows the agent mark, so the status glyph an agent puts before its title would repeat it.
    @Test(arguments: [
        ("✳ Fix the login bug", "Fix the login bug - Claude"),
        ("⠂ Review the API", "Review the API - Claude"),
        ("· Thinking", "Thinking - Claude"),
        ("✳", "✳ - Claude"),
        ("(draft) notes", "(draft) notes - Claude"),
        ("~/work/app", "app - Claude"),
        ("/Users/x/work/app", "app - Claude"),
    ])
    func labelsDropTheStatusGlyphOfTheTitle(title: String, label: String) {
        #expect(AgentLine(terminal: one, title: title, status: status(.running)).label == label)
    }

    @Test func aTabWithNoTitleIsCalledTerminal() {
        #expect(AgentLine.lines(of: [one], titles: [:], agents: [one: status(.idle)]).map(\.label) == ["Terminal - Claude"])
    }

    /// The age tells how long an agent has waited or been done, in the shortest unit that still means something.
    @Test(arguments: [(0, "now"), (59, "now"), (60, "1m"), (3599, "59m"), (3600, "1h"), (86399, "23h"), (86400, "1d"), (259_200, "3d"), (-5, "now")])
    func agesAreShort(seconds: Double, expected: String) {
        let since = Date(timeIntervalSince1970: 1000)

        #expect(AgentLine.age(from: since, to: since.addingTimeInterval(seconds)) == expected)
    }

    @Test func aSpaceShowsTheMostUrgentStateOfItsAgents() {
        let model = WorkspaceModel()
        model.agents = [
            .scratchpad: [line(.done), line(.waiting, two)],
            .project(app.id): [line(.idle)],
            .worktree("/w/app/feature"): [line(.running)],
        ]

        #expect(model.urgentState(of: [.scratchpad]) == .waiting)
        #expect(model.urgentState(of: [.project(app.id), .worktree("/w/app/feature")]) == .running)
        #expect(model.urgentState(of: [.worktree("/w/none")]) == nil)
    }

    /// A finished turn whose background subagent works must not read as done, or the user leaves work that still runs.
    @Test func aDoneAgentWithARunningSubagentShowsAsRunning() {
        let model = WorkspaceModel()
        let working = AgentStatus(
            kind: claude, state: .done, since: Date(timeIntervalSince1970: 1000), processID: 10, agentSession: "s",
            detail: AgentDetail(subagents: [Subagent(id: "t1", agent: "a9")]),
        )
        model.agents = [.scratchpad: [AgentLine(terminal: one, title: "work", status: working), line(.idle, two)]]

        #expect(model.agents[.scratchpad]?.first?.state == .running)
        #expect(model.urgentState(of: [.scratchpad]) == .running)
    }

    /// A collapsed project hides its rows, so its header must stand for the agents in all of them.
    @Test func aProjectHeaderCoversItsBaseAndItsWorktrees() {
        let model = WorkspaceModel()
        let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
        let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false), isMissing: false)
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature])]

        #expect(model.spaces(of: app.id) == [.project(app.id), .worktree("/w/app/feature")])
        #expect(WorkspaceModel().spaces(of: app.id) == [.project(app.id)])
    }

    /// A listed agent shows its state on its own line, so a second icon on the row would repeat it and push the pull request glyph aside.
    @Test func onlyACollapsedHeaderShowsTheStateOfItsAgentsOnTheRow() {
        let model = WorkspaceModel()
        let base = Worktree(path: "/work/app", head: "abc1234", branch: "main", isPrunable: false)
        let feature = WorktreeRow(Worktree(path: "/w/app/feature", head: "def5678", branch: "feature", isPrunable: false), isMissing: false)
        model.repositories = [app.id: RepositoryRows(base: base, worktrees: [feature])]
        model.agents = [.project(app.id): [line(.done)], .worktree("/w/app/feature"): [line(.running, two)]]

        #expect(model.rowState(of: .header(app, isExpanded: false, isBusy: false)) == .running)
        #expect(model.rowState(of: .header(app, isExpanded: true, isBusy: false)) == nil)
        #expect(model.rowState(of: .base(app, label: "main", pullRequest: nil)) == nil)
        #expect(model.rowState(of: .worktree(feature)) == nil)
        #expect(model.rowState(of: .project(app, isMissing: false)) == nil)
    }

    @Test func eachSpaceOpensAndClosesItsOwnAgentList() {
        let model = WorkspaceModel()

        model.toggleAgents(.scratchpad)
        model.toggleAgents(.project(app.id))
        model.toggleAgents(.scratchpad)

        #expect(model.agentsCollapsed == [.project(app.id)])
    }

    @Test func onlyAListOfMoreThanOneAgentCanCollapse() {
        #expect(!AgentLine.canCollapse([line(.done)]))
        #expect(AgentLine.canCollapse([line(.done), line(.running, two)]))
    }

    @Test func aSpaceRanksByItsNewestChangeAndWaitsWhenAnyOfItsAgentsWaits() {
        let older = AgentLine(terminal: one, title: "a", status: status(.waiting))
        let newer = AgentLine(
            terminal: two,
            title: "b",
            status: AgentStatus(kind: claude, state: .done, since: Date(timeIntervalSince1970: 3000), processID: 11, agentSession: "t"),
        )

        #expect(AgentLine.activity(of: [older, newer]) == SpaceActivity(state: .waiting, latest: Date(timeIntervalSince1970: 3000)))
        #expect(AgentLine.activity(of: [newer]).isWaiting == false)
    }

    @Test func anUnknownKindShowsItsRawNameAndTheGenericIcon() {
        #expect(AgentLook(AgentKind(rawValue: "codex")) == AgentLook(name: "codex", symbol: AgentLook.genericSymbol))
        #expect(AgentLook(claude).name == "Claude")
        #expect(AgentLook(claude).symbol != AgentLook.genericSymbol)
    }
}
