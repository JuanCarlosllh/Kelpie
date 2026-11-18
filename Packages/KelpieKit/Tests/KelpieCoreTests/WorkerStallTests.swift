import Foundation
import KelpieCore
import Testing

struct WorkerStallTests {
    private let claude = AgentKind(rawValue: "claude")
    private let ended = Date(timeIntervalSince1970: 10000)

    private func agent(_ state: AgentState, since: Date) -> AgentStatus {
        AgentStatus(kind: claude, state: state, since: since, processID: 1, agentSession: "s")
    }

    private func minutes(_ count: Double) -> Date {
        ended.addingTimeInterval(count * 60)
    }

    private func stall(
        worker: AgentState = .done, activity: [ActivityEntry] = [], approval: PendingApproval? = nil, orchestrator: AgentStatus? = nil, at now: Date,
    ) -> Date? {
        WorkerStall.since(worker: agent(worker, since: ended), activity: activity, approval: approval, orchestrator: orchestrator, now: now)
    }

    @Test func aDoneWorkerNobodyMovedOnStallsAfterFiveMinutes() {
        #expect(stall(at: minutes(4.9)) == nil)
        #expect(stall(at: minutes(6)) == minutes(5))
    }

    /// Recording a step such as "awaiting merge" parks a worker on purpose.
    @Test func anythingTheOrchestratorDidAfterTheTurnEndedClearsTheStall() {
        let step = ActivityEntry.step("awaiting merge", at: minutes(1))
        let before = ActivityEntry.step("work", at: minutes(-1))
        let kelpie = ActivityEntry.pullRequestOpened(42, at: minutes(1))

        #expect(stall(activity: [step], at: minutes(10)) == nil)
        #expect(stall(activity: [before, kelpie], at: minutes(10)) == minutes(5))
    }

    @Test func theClockRunsOnlyWhileTheOrchestratorDoesNotRun() {
        #expect(stall(orchestrator: agent(.running, since: minutes(-1)), at: minutes(30)) == nil)
        #expect(stall(orchestrator: agent(.done, since: minutes(20)), at: minutes(24)) == nil)
        #expect(stall(orchestrator: agent(.idle, since: minutes(20)), at: minutes(26)) == minutes(25))
        #expect(stall(orchestrator: agent(.waiting, since: minutes(-3)), at: minutes(6)) == minutes(5))
    }

    @Test func aWorkerThatRunsWaitsOrAwaitsAnApprovalIsNeverStalled() {
        let approval = PendingApproval(summary: "plan", raised: minutes(1))

        #expect(stall(worker: .running, at: minutes(10)) == nil)
        #expect(stall(worker: .waiting, at: minutes(10)) == nil)
        #expect(stall(worker: .idle, at: minutes(10)) == nil)
        #expect(stall(approval: approval, at: minutes(10)) == nil)
    }

    @Test func aNudgeNamesTheWorkerHowLongItWaitedAndWhatWouldMoveItOn() {
        let text = WorkerStall.nudge(worker: "KEL-142", terminal: TerminalID(rawValue: 7), ended: ended, now: minutes(7))

        #expect(text.hasPrefix("KEL-142 in terminal 7 finished its turn 7m ago, and nothing moved it on."))
        #expect(text.contains("kelpie worker show 7"))
        #expect(text.contains("approval"))
        #expect(text.contains("step"))
    }

    @Test func aStalledWorkerNeedsYouAndWaitsSinceItStalled() throws {
        let snapshot = WorkerSnapshot(terminal: TerminalID(rawValue: 7), project: "app", worktree: "/w", branch: "x", agent: .done, stalled: true)
        let row = WorkerRow(worker: snapshot, since: ended, stalled: minutes(5))

        #expect(row.group == .needsYou)
        let group = try #require(WorkerDashboard.groups(of: [row]).first)
        #expect(group.rows == [row])
    }
}
