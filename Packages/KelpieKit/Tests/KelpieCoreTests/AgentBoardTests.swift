import Foundation
import KelpieCore
import Testing

struct AgentBoardTests {
    private let app = ProjectID(rawValue: 1)
    private let api = ProjectID(rawValue: 2)

    private func card(
        _ id: Int,
        _ state: AgentState,
        at seconds: Double,
        project: ProjectID? = ProjectID(rawValue: 1),
        title: String = "agent",
        branch: String? = nil,
        issue: String? = nil,
    ) -> BoardCard {
        let name = project.map { $0.rawValue == 1 ? "Kelpie" : "Asset API" } ?? "Scratchpad"
        return BoardCard(
            terminal: TerminalID(rawValue: id),
            space: project.map(Space.project) ?? .scratchpad,
            project: project,
            projectName: name,
            title: title,
            branch: branch,
            issue: issue,
            state: state,
            since: Date(timeIntervalSince1970: seconds),
        )
    }

    private func ids(_ column: BoardColumn) -> [Int] {
        column.cards.map(\.terminal.rawValue)
    }

    @Test func theColumnsRunFromNeedsYouToIdle() {
        let lanes = AgentBoard.lanes(of: [], filter: BoardFilter(), by: .none)

        #expect(lanes.count == 1)
        #expect(lanes[0].columns.map(\.state) == [.waiting, .running, .done, .idle])
        #expect(lanes[0].columns.flatMap(\.cards).isEmpty)
    }

    /// The agent that has waited longest needs the user first, and elsewhere the latest change leads.
    @Test func needsYouSortsByLongestWaitAndTheOthersByLatestChange() {
        let cards = [
            card(1, .waiting, at: 300), card(2, .waiting, at: 100), card(3, .waiting, at: 200),
            card(4, .running, at: 100), card(5, .running, at: 300), card(6, .done, at: 50), card(7, .done, at: 60),
        ]

        let columns = AgentBoard.lanes(of: cards, filter: BoardFilter(), by: .none)[0].columns

        #expect(ids(columns[0]) == [2, 3, 1])
        #expect(ids(columns[1]) == [5, 4])
        #expect(ids(columns[2]) == [7, 6])
        #expect(ids(columns[3]).isEmpty)
    }

    @Test(arguments: [
        ("fix-login", [1]),
        ("FEATURE/", [2]),
        ("api-12", [3]),
        ("asset", [3]),
        ("scratch", [4]),
        ("  ", [1, 2, 3, 4]),
        ("nothing", []),
    ] as [(String, [Int])])
    func theQueryMatchesTheAgentBranchProjectAndIssue(query: String, expected: [Int]) {
        let cards = [
            card(1, .running, at: 1, title: "fix-login"),
            card(2, .running, at: 2, branch: "feature/grid"),
            card(3, .running, at: 3, project: api, issue: "API-12"),
            card(4, .running, at: 4, project: nil),
        ]

        let shown = AgentBoard.lanes(of: cards, filter: BoardFilter(query: query), by: .none)[0].columns[1]

        #expect(Set(ids(shown)) == Set(expected))
    }

    @Test func aHiddenProjectHidesItsAgentsButNeverTheScratchpad() {
        let cards = [card(1, .idle, at: 1), card(2, .idle, at: 2, project: api), card(3, .idle, at: 3, project: nil)]

        let shown = AgentBoard.lanes(of: cards, filter: BoardFilter(hidden: [app]), by: .none)[0].columns[3]

        #expect(ids(shown) == [3, 2])
    }

    @Test func projectLanesFollowTheCardOrderAndSkipEmptyProjects() {
        let cards = [card(1, .idle, at: 1, project: nil), card(2, .done, at: 2, project: api), card(3, .waiting, at: 3), card(4, .idle, at: 4, project: api)]

        let lanes = AgentBoard.lanes(of: cards, filter: BoardFilter(hidden: [app]), by: .project)

        #expect(lanes.map(\.project) == [nil, api])
        #expect(lanes.map(\.name) == ["Scratchpad", "Asset API"])
        #expect(lanes.map(\.count) == [1, 2])
        #expect(lanes.map(\.id) == ["scratchpad", "project-2"])
    }

    private func orchestratorCard(_ id: Int, at seconds: Double) -> BoardCard {
        BoardCard(
            terminal: TerminalID(rawValue: id), space: .orchestrator, project: nil, projectName: "Orchestrator", title: "claude",
            state: .running, since: Date(timeIntervalSince1970: seconds),
        )
    }

    /// The orchestrator is no Scratchpad agent, so it gets a lane of its own, first, as its row sits above the Scratchpad.
    @Test func theOrchestratorGetsTheFirstLaneOfItsOwn() {
        let cards = [card(1, .idle, at: 1, project: nil), card(2, .done, at: 2, project: api), orchestratorCard(3, at: 3)]

        let lanes = AgentBoard.lanes(of: cards, filter: BoardFilter(), by: .project)

        #expect(lanes.map(\.id) == ["orchestrator", "scratchpad", "project-2"])
        #expect(lanes.map(\.name) == ["Orchestrator", "Scratchpad", "Asset API"])
        #expect(lanes.map(\.isOrchestrator) == [true, false, false])
        #expect(lanes[0].count == 1)
    }

    @Test func withoutSwimlanesTheOrchestratorSharesTheSingleLane() {
        let lanes = AgentBoard.lanes(of: [card(1, .running, at: 1), orchestratorCard(3, at: 3)], filter: BoardFilter(), by: .none)

        #expect(lanes.map(\.id) == ["all"])
        #expect(lanes[0].count == 2)
    }

    @Test func onlyDoneAndIdleAgentsAreBetweenTurns() {
        #expect(AgentState.allCases.filter { card(1, $0, at: 1).isBetweenTurns } == [.idle, .done])
    }

    @Test func theSummaryCountsEveryLaneAndNamesWaitingOnlyWhenSomeoneWaits() {
        let cards = [card(1, .waiting, at: 1), card(2, .waiting, at: 2, project: api), card(3, .running, at: 3), card(4, .idle, at: 4)]
        let lanes = AgentBoard.lanes(of: cards, filter: BoardFilter(), by: .project)

        #expect(AgentBoard.summary(of: AgentBoard.counts(of: lanes)) == "2 need you · 1 working · 0 done · 1 idle")
        #expect(AgentBoard.summary(of: [.waiting: 1]) == "1 needs you · 0 working · 0 done · 0 idle")
        #expect(AgentBoard.summary(of: [:]) == "0 working · 0 done · 0 idle")
    }

    @Test func theSnapshotListsTerminalsPerLaneAndColumn() throws {
        let lanes = AgentBoard.lanes(of: [card(1, .waiting, at: 1), card(2, .done, at: 2)], filter: BoardFilter(), by: .none)

        let snapshot = ControlPanelSnapshot(isShown: true, filter: BoardFilter(query: "x", hidden: [api, app]), lanes: .none, board: lanes)
        let json = try JSONEncoder().encode(snapshot)

        #expect(snapshot.hidden == [app, api])
        #expect(snapshot.board[0].columns.map(\.terminals) == [[TerminalID(rawValue: 1)], [], [TerminalID(rawValue: 2)], []])
        #expect(try JSONDecoder().decode(ControlPanelSnapshot.self, from: json) == snapshot)
    }
}

struct AgentBoardKeysTests {
    private func card(_ id: Int, _ state: AgentState, at seconds: Double, project: Int = 1) -> BoardCard {
        BoardCard(
            terminal: TerminalID(rawValue: id),
            space: .project(ProjectID(rawValue: project)),
            project: ProjectID(rawValue: project),
            projectName: "p\(project)",
            title: "a",
            state: state,
            since: Date(timeIntervalSince1970: seconds),
        )
    }

    private var lanes: [BoardLane] {
        AgentBoard.lanes(of: [card(1, .waiting, at: 1), card(2, .waiting, at: 2), card(3, .done, at: 3)], filter: BoardFilter(), by: .none)
    }

    private func step(_ step: BoardStep, from id: Int?) -> Int? {
        AgentBoard.step(step, from: id.map { TerminalID(rawValue: $0) }, in: lanes)?.rawValue
    }

    @Test func withoutACurrentCardTheFirstCardIsChosen() {
        #expect(step(.down, from: nil) == 1)
        #expect(step(.left, from: 99) == 1)
        #expect(AgentBoard.step(.down, from: nil, in: AgentBoard.lanes(of: [], filter: BoardFilter(), by: .none)) == nil)
    }

    @Test func upAndDownWalkTheCardsAndStopAtTheEnds() {
        #expect(step(.down, from: 1) == 2)
        #expect(step(.down, from: 2) == 3)
        #expect(step(.down, from: 3) == 3)
        #expect(step(.up, from: 1) == 1)
    }

    @Test func leftAndRightSkipEmptyColumnsAndKeepTheRow() {
        #expect(step(.right, from: 2) == 3)
        #expect(step(.left, from: 3) == 1)
        #expect(step(.right, from: 3) == 3)
    }

    @Test func filterAndLanesArgumentsParse() throws {
        let filter = try ControlPanelFilterRequest(arguments: ["text": "api", "hidden": "1, 3"])
        let keep = try ControlPanelFilterRequest(arguments: ["hidden": ""])

        #expect(filter.applied(to: BoardFilter()) == BoardFilter(query: "api", hidden: [ProjectID(rawValue: 1), ProjectID(rawValue: 3)]))
        #expect(keep.applied(to: BoardFilter(query: "x", hidden: [ProjectID(rawValue: 2)])) == BoardFilter(query: "x"))
        #expect(try ControlPanelLanesRequest(arguments: ["by": "project"]).lanes == .project)
        #expect(throws: CommandError.self) { try ControlPanelFilterRequest(arguments: ["hidden": "a"]) }
        #expect(throws: CommandError.self) { try ControlPanelFilterRequest(arguments: ["query": "a"]) }
        #expect(throws: CommandError.self) { try ControlPanelLanesRequest(arguments: ["by": "status"]) }
        #expect(throws: CommandError.self) { try ControlPanelLanesRequest(arguments: [:]) }
    }

    @Test func onlyAChangeOfDetailIsADetailOnlyChange() {
        let base = AgentStatus(kind: AgentKind(rawValue: "claude"), state: .running, since: .distantPast, processID: 1, agentSession: "s")
        let tool = AgentStatus(
            kind: AgentKind(rawValue: "claude"), state: .running, since: .distantPast, processID: 1, agentSession: "s", detail: AgentDetail(tool: "Bash"),
        )
        let done = AgentStatus(kind: AgentKind(rawValue: "claude"), state: .done, since: .distantFuture, processID: 1, agentSession: "s")

        #expect(tool.differsOnlyInDetail(from: base))
        #expect(!base.differsOnlyInDetail(from: base))
        #expect(!done.differsOnlyInDetail(from: base))
    }

    @Test func aNewQuestionWhileWaitingIsMoreThanDetail() {
        func waiting(_ question: String?, tool: String? = nil) -> AgentStatus {
            AgentStatus(
                kind: AgentKind(rawValue: "claude"), state: .waiting, since: .distantPast, processID: 1, agentSession: "s",
                detail: AgentDetail(tool: tool, question: question, choices: AgentChoices(kind: .question, labels: ["English", "Spanish"])),
            )
        }

        #expect(!waiting("Which language?").differsOnlyInDetail(from: waiting(nil)))
        #expect(waiting("Which language?", tool: "AskUserQuestion").differsOnlyInDetail(from: waiting("Which language?")))
    }

    @Test func onlyAWaitingAgentWaitsOnSomething() {
        let detail = AgentDetail(question: "Which language?")
        let waiting = AgentStatus(kind: AgentKind(rawValue: "claude"), state: .waiting, since: .distantPast, processID: 1, agentSession: "s", detail: detail)
        let running = AgentStatus(kind: AgentKind(rawValue: "claude"), state: .running, since: .distantPast, processID: 1, agentSession: "s", detail: detail)

        #expect(waiting.waitingOn == detail)
        #expect(running.waitingOn == nil)
    }
}

struct AgentBoardAgeTests {
    @Test(arguments: [(0.0, "0s"), (42, "42s"), (60, "1m"), (3599, "59m"), (3900, "1h 5m"), (90000, "1d"), (-5, "0s")])
    func theAgeCountsSecondsThenMinutesThenHours(seconds: Double, text: String) {
        let since = Date(timeIntervalSince1970: 1000)

        #expect(AgentBoard.age(from: since, to: since.addingTimeInterval(seconds)) == text)
    }
}
