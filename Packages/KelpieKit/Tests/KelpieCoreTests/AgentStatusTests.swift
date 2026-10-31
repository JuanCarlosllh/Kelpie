import Foundation
import KelpieCore
import Testing

struct AgentStatusTests {
    private let claude = AgentKind(rawValue: "claude")
    private let earlier = Date(timeIntervalSince1970: 1000)
    private let now = Date(timeIntervalSince1970: 2000)

    private func report(_ change: AgentChange, session: String = "one", process: Int32 = 10) -> AgentReport {
        AgentReport(kind: claude, agentSession: session, processID: process, change: change)
    }

    private func status(_ state: AgentState, session: String = "one", process: Int32 = 10) -> AgentStatus {
        AgentStatus(kind: claude, state: state, since: earlier, processID: process, agentSession: session)
    }

    @Test func aFirstReportStartsTheStatusNow() {
        let next = AgentStatus.after(report(.idle), current: nil, now: now)

        #expect(next == AgentStatus(kind: claude, state: .idle, since: now, processID: 10, agentSession: "one"))
    }

    /// A repeated "running" from every tool must not reset the age the sidebar shows.
    @Test func theSameStateKeepsItsTimeAndANewStateStartsANewOne() {
        #expect(AgentStatus.after(report(.running), current: status(.running), now: now)?.since == earlier)
        #expect(AgentStatus.after(report(.done), current: status(.running), now: now) == AgentStatus(
            kind: claude, state: .done, since: now, processID: 10, agentSession: "one",
        ))
    }

    /// `/clear` starts a new agent session in the same process, and its reports must not be lost.
    @Test func aNewSessionOfTheSameProcessReplacesTheStatus() {
        let next = AgentStatus.after(report(.idle, session: "two"), current: status(.running), now: now)

        #expect(next?.agentSession == "two")
        #expect(next?.state == .idle)
    }

    /// A `claude -p` that the agent starts in its own terminal must not take over the line of the agent.
    @Test(arguments: [AgentChange.idle, .running, .working, .waiting, .settled, .done, .ended])
    func anotherProcessIsIgnoredWhileAStatusExists(change: AgentChange) {
        let current = status(.running)

        #expect(AgentStatus.after(report(change, session: "nested", process: 99), current: current, now: now) == current)
    }

    @Test func anEndClearsOnlyTheCurrentSession() {
        #expect(AgentStatus.after(report(.ended), current: status(.done), now: now) == nil)
        #expect(AgentStatus.after(report(.ended, session: "old"), current: status(.idle, session: "new"), now: now) == status(.idle, session: "new"))
        #expect(AgentStatus.after(report(.ended), current: nil, now: now) == nil)
    }

    /// A parallel tool that finishes while a permission dialog is open must not hide the dialog.
    @Test(arguments: [
        (AgentState.waiting, AgentState.waiting),
        (.running, .running),
        (.idle, .running),
        (.done, .running),
    ])
    func workingKeepsAWaitingAgentWaiting(current: AgentState, expected: AgentState) {
        #expect(AgentStatus.after(report(.working), current: status(current), now: now)?.state == expected)
    }

    /// The idle notification only repairs a turn that an interrupt left running.
    @Test(arguments: [
        (AgentState.running, AgentState.done),
        (.waiting, .waiting),
        (.idle, .idle),
        (.done, .done),
    ])
    func settledMovesOnlyARunningAgentToDone(current: AgentState, expected: AgentState) {
        #expect(AgentStatus.after(report(.settled), current: status(current), now: now)?.state == expected)
    }

    @Test func settledWithNoAgentShowsNoAgent() {
        #expect(AgentStatus.after(report(.settled), current: nil, now: now) == nil)
    }

    /// No hook runs between a permission grant and the tool run, so the answer key is the only signal.
    @Test(arguments: [[0x0D], Array("1".utf8), Array("y".utf8), [0x1B]] as [[UInt8]])
    func aKeyFromTheUserAnswersAWaitingAgent(bytes: [UInt8]) {
        let next = status(.waiting).afterInput(bytes, now: now)

        #expect(next.state == .running)
        #expect(next.since == now)
    }

    /// Focus reports, arrows and pastes arrive while the user only looks at the tab or moves in a list.
    @Test(arguments: [Array("\u{1B}[I".utf8), Array("\u{1B}[O".utf8), Array("\u{1B}[A".utf8), Array("\u{1B}[200~text\u{1B}[201~".utf8), []] as [[UInt8]])
    func escapeSequencesDoNotAnswer(bytes: [UInt8]) {
        #expect(status(.waiting).afterInput(bytes, now: now) == status(.waiting))
    }

    @Test(arguments: [AgentState.idle, .running, .done])
    func inputChangesNothingWhenTheAgentIsNotWaiting(state: AgentState) {
        #expect(status(state).afterInput([0x0D], now: now) == status(state))
    }

    @Test func theMostUrgentStateIsWaitingThenRunningThenDoneThenIdle() {
        #expect(AgentState.allCases.sorted(by: >) == [.waiting, .running, .done, .idle])
        #expect([AgentState.done, .idle, .running].max() == .running)
    }

    @Test func aKindEncodesAsItsName() throws {
        let data = try JSONEncoder().encode(claude)

        #expect(String(data: data, encoding: .utf8) == "\"claude\"")
    }
}
