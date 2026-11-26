import Foundation
import KelpieCore
import Testing

struct SubagentTests {
    private let claude = AgentKind(rawValue: "claude")
    private let earlier = Date(timeIntervalSince1970: 1000)
    private let now = Date(timeIntervalSince1970: 2000)

    private func report(_ change: AgentChange, _ subagent: SubagentChange? = nil, detail: AgentDetail? = nil, toolUse: String? = nil) -> AgentReport {
        AgentReport(kind: claude, agentSession: "one", processID: 10, change: change, detail: detail, toolUse: toolUse, subagent: subagent)
    }

    private func status(_ state: AgentState, _ subagents: [Subagent] = [], asking: String? = nil) -> AgentStatus {
        let detail = AgentDetail(question: asking.map { _ in "Allow?" }, toolUse: asking, asking: asking, subagents: subagents)
        return AgentStatus(kind: claude, state: state, since: earlier, processID: 10, agentSession: "one", detail: detail, started: earlier)
    }

    private func after(_ report: AgentReport, _ current: AgentStatus?) -> AgentStatus? {
        AgentStatus.after(report, current: current, now: now)
    }

    private let explore = Subagent(id: "t1", type: "Explore", task: "Find callers")
    private let exploreDone = Subagent(id: "t1", type: "Explore", task: "Find callers", isRunning: false)

    @Test func aForegroundSubagentRunsUntilItsCallEnds() {
        let started = after(report(.working, .started(explore)), status(.running))
        let ended = after(report(.working, .finished(call: "t1")), started)

        #expect(started?.detail.subagents == [explore])
        #expect(ended?.detail.subagents == [exploreDone])
        #expect(started?.since == earlier)
    }

    /// A background subagent outlives the turn that started it, and its stop event ends it.
    @Test func aBackgroundSubagentRunsPastTheTurnUntilItStops() {
        let launched = after(report(.working, .launched(call: "t1", agent: "a9")), status(.running, [explore]))
        let turnEnded = after(report(.done), launched)
        let stopped = after(report(.background, .stopped(agent: "a9")), turnEnded)

        #expect(turnEnded?.detail.subagents.map(\.isRunning) == [true])
        #expect(stopped?.state == .done)
        #expect(stopped?.since == turnEnded?.since)
        #expect(stopped?.detail.subagents.map(\.isRunning) == [false])
    }

    private let fork = Subagent(id: "a5", type: "general-purpose", agent: "a5")

    /// A slash command that forks starts its subagent with no tool call, and the worker is idle while it works.
    @Test func aSubagentThatStartsOnItsOwnRunsUntilItStops() {
        let started = after(report(.background, .spawned(fork)), status(.idle))
        let stopped = after(report(.background, .stopped(agent: "a5")), started)
        let resumed = after(report(.background, .spawned(fork)), stopped)

        #expect(started?.detail.subagents == [fork])
        #expect(started?.shownState == .running)
        #expect(stopped?.detail.subagents.map(\.isRunning) == [false])
        #expect(resumed?.detail.subagents == [fork])
    }

    /// Every subagent reports its start, so one that a call already listed must not show twice.
    @Test func aStartOfASubagentThatACallListedAddsNothing() {
        let background = Subagent(id: "t1", type: "Explore", task: "Find callers", agent: "a9")
        let other = Subagent(id: "a9", type: "Explore", agent: "a9")

        #expect(after(report(.background, .spawned(other)), status(.running, [explore]))?.detail.subagents == [explore])
        #expect(after(report(.background, .spawned(other)), status(.running, [background]))?.detail.subagents == [background])
    }

    @Test func aSkillThatForksReplacesTheSubagentItsStartListed() {
        let skill = Subagent(id: "t5", type: "skill", task: "/kit:analyze", agent: "a5")

        let named = after(report(.working, .started(skill)), status(.running, [exploreDone, fork]))

        #expect(named?.detail.subagents == [exploreDone, skill])
    }

    @Test func aTurnThatEndsEndsItsForegroundSubagents() {
        #expect(after(report(.done), status(.running, [explore]))?.detail.subagents.map(\.isRunning) == [false])
        #expect(status(.running, [explore]).afterInput([0x1B], now: now).detail.subagents.map(\.isRunning) == [false])
    }

    @Test func aNewPromptKeepsOnlyTheRunningSubagents() {
        let background = Subagent(id: "t2", agent: "a9")
        let current = status(.done, [exploreDone, background])

        let next = after(report(.running, detail: AgentDetail(prompt: "next")), current)

        #expect(next?.detail.subagents == [background])
    }

    /// A subagent works on while its agent waits or has finished, and only the tool that asked ends the wait.
    @Test func backgroundWorkKeepsTheStateAndEndsOnlyItsOwnWait() {
        #expect(after(report(.background, detail: AgentDetail(tool: "Bash")), status(.done))?.state == .done)
        #expect(after(report(.background, toolUse: "t9"), status(.waiting, asking: "t8"))?.state == .waiting)
        #expect(after(report(.background, toolUse: "t8"), status(.waiting, asking: "t8"))?.state == .running)
        #expect(after(report(.background), nil) == nil)
    }

    @Test func pastTheLimitTheOldestFinishedSubagentsGoFirst() {
        let finished = (0 ..< 4).map { Subagent(id: "f\($0)", isRunning: false) }
        let running = (0 ..< AgentDetail.subagentLimit - 4).map { Subagent(id: "r\($0)") }
        let full = AgentDetail(subagents: finished + running)

        let next = full.applying(.started(Subagent(id: "new")))

        #expect(next.subagents.count == AgentDetail.subagentLimit)
        #expect(next.subagents.first?.id == "f1")
        #expect(next.subagents.last?.id == "new")
    }

    @Test(arguments: [
        ([true, true, false], true, "2 of 3 subagents running"),
        ([true, true, false], false, "2 of 3 running"),
        ([true], true, "1 subagent running"),
        ([false, false], true, "2 subagents"),
        ([false], false, "1"),
    ])
    func theSummaryCountsTheRunningSubagents(running: [Bool], noun: Bool, summary: String) {
        let subagents = running.enumerated().map { Subagent(id: "t\($0.offset)", isRunning: $0.element) }

        #expect(Subagent.summary(of: subagents, noun: noun) == summary)
    }

    @Test func aDetailFromAnOlderHostHasNoSubagents() throws {
        let detail = try JSONDecoder().decode(AgentDetail.self, from: Data(#"{"prompt":"fix"}"#.utf8))

        #expect(detail == AgentDetail(prompt: "fix"))
    }

    @Test func aReportCarriesItsSubagentChangeThroughJSON() throws {
        for change in [SubagentChange.launched(call: "t1", agent: "a9"), .spawned(fork)] {
            let sent = report(.background, change)

            let read = try JSONDecoder().decode(AgentReport.self, from: JSONEncoder().encode(sent))

            #expect(read == sent)
        }
    }

    /// The user still waits on an agent whose background subagents work, so the board never files it as finished.
    @Test(arguments: [AgentState.done, .idle])
    func anAgentBetweenTurnsWithARunningSubagentIsWorkingOnTheBoard(state: AgentState) {
        let background = Subagent(id: "t2", agent: "a9")

        #expect(status(state, [exploreDone, background]).shownState == .running)
        #expect(status(state, [exploreDone]).shownState == state)
        #expect(status(.waiting, [background]).shownState == .waiting)
    }
}
