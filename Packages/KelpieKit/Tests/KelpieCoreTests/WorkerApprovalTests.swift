import Foundation
@testable import KelpieCore
import Testing

struct WorkerApprovalTests {
    private let session = SessionID(rawValue: "aaaaaaaaaaaa")!
    private let terminal = TerminalID(rawValue: 7)
    private let raised = Date(timeIntervalSince1970: 5000)

    private func roster() -> WorkerRoster {
        WorkerRoster([
            OwnedWorker(session: session, project: "/src/app", worktree: "/w/app/x", branch: "x", started: Date(timeIntervalSince1970: 1000)),
            OwnedWorker(
                session: SessionID(rawValue: "bbbbbbbbbbbb")!, project: "/src/app", worktree: "/w/app/y", branch: "y",
                started: Date(timeIntervalSince1970: 1000),
            ),
        ])
    }

    @Test func anApprovalWaitsOnTheWorkerUntilTheUserDecides() throws {
        var roster = roster()

        try roster.ask(session, of: terminal, summary: "Plan ready: 3 stories", at: raised)

        #expect(roster.workers[0].approval == PendingApproval(summary: "Plan ready: 3 stories", raised: raised))
        #expect(roster.pendingApprovals == 1)
        let decided = try roster.decide(session, of: terminal)
        #expect(decided.summary == "Plan ready: 3 stories")
        #expect(roster.workers[0].approval == nil)
        #expect(roster.pendingApprovals == 0)
    }

    @Test func aWorkerHoldsOneApprovalAtATime() throws {
        var roster = roster()
        try roster.ask(session, of: terminal, summary: "first", at: raised)

        #expect(throws: CommandError.invalidArguments("the worker in terminal 7 already waits for an approval, which only the user can grant or refuse")) {
            try roster.ask(session, of: terminal, summary: "second", at: raised)
        }
        #expect(roster.workers[0].approval?.summary == "first")
    }

    @Test func aDecisionNeedsAPendingApproval() {
        var roster = roster()

        #expect(throws: CommandError.invalidArguments("the worker in terminal 7 has no pending approval")) { try roster.decide(session, of: terminal) }
    }

    @Test func anApprovalNeedsATerminalAndASummary() throws {
        #expect(try WorkerApprovalRequest(arguments: ["terminal": "7", "summary": " Plan ready \n"])
            == WorkerApprovalRequest(terminal: terminal, summary: "Plan ready"))
        #expect(throws: CommandError.invalidArguments("summary is required, such as what the user approves")) {
            try WorkerApprovalRequest(arguments: ["terminal": "7", "summary": " "])
        }
    }

    @Test func aDecisionTakesAnOptionalNote() throws {
        #expect(try ApprovalDecision(arguments: ["terminal": "7"], granted: true) == ApprovalDecision(terminal: terminal, granted: true, note: nil))
        #expect(try ApprovalDecision(arguments: ["terminal": "7", "note": " "], granted: false).note == nil)
        #expect(try ApprovalDecision(arguments: ["terminal": "7", "note": "Drop story 3"], granted: false).note == "Drop story 3")
        #expect(throws: CommandError.invalidArguments("unknown argument summary")) {
            try ApprovalDecision(arguments: ["terminal": "7", "summary": "x"], granted: true)
        }
    }

    @Test func theEventCarriesTheDecisionAndTheNote() {
        let granted = ApprovalDecision(terminal: terminal, granted: true, note: nil).event
        let refused = ApprovalDecision(terminal: terminal, granted: false, note: "Drop story 3").event

        #expect(granted.line == "approval terminal=7 decision=granted")
        #expect(refused.line == #"approval terminal=7 decision=refused note="Drop story 3""#)
    }

    @Test func grantAndRefuseStayOffTheOrchestratorSocket() {
        let ids = CommandDescriptor.orchestration.map(\.id)

        #expect(ids.contains(CommandDescriptor.approveWorker.id))
        #expect(!ids.contains(CommandDescriptor.grantApproval.id))
        #expect(!ids.contains(CommandDescriptor.refuseApproval.id))
    }
}
