import Foundation
@testable import KelpieCore
import Testing

struct WorkerDashboardTests {
    private func row(_ terminal: Int, _ agent: AgentState?, at seconds: Double? = nil, approvalAt raised: Double? = nil) -> WorkerRow {
        let worker = WorkerSnapshot(
            terminal: TerminalID(rawValue: terminal), project: "app", worktree: "/w/app/\(terminal)", branch: "b\(terminal)", agent: agent,
        )
        let approval = raised.map { PendingApproval(summary: "Plan ready", raised: Date(timeIntervalSince1970: $0)) }
        return WorkerRow(worker: worker, since: seconds.map { Date(timeIntervalSince1970: $0) }, approval: approval)
    }

    private func grouped(_ rows: [WorkerRow]) -> [String] {
        WorkerDashboard.groups(of: rows).map { "\($0.group.rawValue): \($0.rows.map(\.id.rawValue))" }
    }

    @Test func rowsGroupAsNeedsYouThenRunningThenDone() {
        let rows = [row(1, .done, at: 10), row(2, .running, at: 10), row(3, .waiting, at: 10), row(4, .idle, at: 10), row(5, nil)]

        #expect(grouped(rows) == ["needsYou: [3]", "running: [2]", "done: [1, 4, 5]"])
    }

    @Test func aGroupWithoutRowsIsLeftOut() {
        #expect(grouped([row(1, .running, at: 10)]) == ["running: [1]"])
        #expect(grouped([]).isEmpty)
    }

    @Test func theLongestWaitComesFirstAndElsewhereTheLatestChange() {
        let rows = [
            row(1, .waiting, at: 30), row(2, .waiting, at: 10),
            row(3, .running, at: 10), row(4, .running, at: 30),
            row(5, nil), row(6, .done, at: 10), row(7, .idle, at: 30),
        ]

        #expect(grouped(rows) == ["needsYou: [2, 1]", "running: [4, 3]", "done: [7, 6, 5]"])
    }

    @Test func rowsThatChangedTogetherKeepTheirTerminalOrder() {
        #expect(grouped([row(9, .running, at: 10), row(4, .running, at: 10)]) == ["running: [4, 9]"])
    }

    @Test func aPendingApprovalNeedsYouWhateverTheAgentDoes() {
        let rows = [row(1, .done, at: 10, approvalAt: 20), row(2, .running, at: 10, approvalAt: 40), row(3, nil, approvalAt: 30), row(4, .done, at: 10)]

        #expect(grouped(rows) == ["needsYou: [1, 3, 2]", "done: [4]"])
    }

    @Test func aWaitingAgentWithAnApprovalWaitsSinceTheEarlierOfBoth() {
        let rows = [row(1, .waiting, at: 50, approvalAt: 5), row(2, .waiting, at: 10)]

        #expect(grouped(rows) == ["needsYou: [1, 2]"])
    }
}
