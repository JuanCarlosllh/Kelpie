import Foundation
@testable import KelpieCore
import Testing

struct OrchestratorHeaderTests {
    private func row(_ terminal: Int, _ agent: AgentState?, approval: Bool = false) -> WorkerRow {
        let worker = WorkerSnapshot(terminal: TerminalID(rawValue: terminal), project: "app", worktree: "/w/\(terminal)", branch: "b\(terminal)", agent: agent)
        return WorkerRow(worker: worker, since: nil, approval: approval ? PendingApproval(summary: "Plan", raised: Date()) : nil)
    }

    @Test func itCountsTheWorkersAndThoseThatNeedYou() {
        let header = OrchestratorHeader(agent: .running, rows: [row(1, .waiting), row(2, .running), row(3, .done, approval: true), row(4, nil)], cap: 6)

        #expect(header.workers == 4)
        #expect(header.needsYou == 2)
        #expect(header.workersText == "4 of 6 workers")
    }

    @Test func eachAllowedWorkerGetsASlotAndOwnedOnesAreFilled() {
        #expect(OrchestratorHeader(agent: nil, rows: [row(1, .running)], cap: 3).slots == [true, false, false])
        #expect(OrchestratorHeader(agent: nil, rows: [], cap: 2).slots == [false, false])
    }

    @Test func workersPastALoweredCapStillGetASlot() {
        let header = OrchestratorHeader(agent: nil, rows: [row(1, .running), row(2, .running), row(3, .done)], cap: 2)

        #expect(header.slots == [true, true, true])
        #expect(header.workersText == "3 of 2 workers")
    }

    @Test func theStateNamesWhatTheOrchestratorDoes() {
        #expect(OrchestratorHeader(agent: nil, rows: [], cap: 4).stateTitle == "Not started")
        #expect(OrchestratorHeader(agent: .running, rows: [], cap: 4).stateTitle == "Running")
        #expect(OrchestratorHeader(agent: .waiting, rows: [], cap: 4).stateTitle == "Waiting")
        #expect(OrchestratorHeader(agent: .idle, rows: [], cap: 4).stateTitle == "Idle")
        #expect(OrchestratorHeader(agent: .done, rows: [], cap: 4).stateTitle == "Idle")
    }
}
