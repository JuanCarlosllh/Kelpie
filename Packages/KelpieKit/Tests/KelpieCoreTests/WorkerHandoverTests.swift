import KelpieCore
import Testing

struct WorkerHandoverTests {
    private let base = ["project": "crew", "name": "form-worker", "prompt": "Fix the login form"]
    private let terminal = TerminalID(rawValue: 7)

    @Test func theEventNamesTheWorkflowThatTheOrchestratorTakesOver() throws {
        let handover = try WorkerHandover(arguments: base.merging(["workflow": "plan-work-review"]) { $1 }, orchestratorIsRunning: true)

        #expect(handover.event(for: terminal).line == "handover terminal=7 workflow=plan-work-review")
    }

    @Test func aWorkerWithoutAWorkflowIsStillHandedOver() throws {
        let handover = try WorkerHandover(arguments: base, orchestratorIsRunning: true)

        #expect(handover.event(for: terminal).line == "handover terminal=7")
    }

    @Test func withoutARunningOrchestratorOnlyAWorkerWithNoWorkflowStarts() throws {
        #expect(try WorkerHandover(arguments: base, orchestratorIsRunning: false).start.workflow == nil)
        #expect(throws: CommandError.invalidArguments(WorkerHandover.needsOrchestrator)) {
            try WorkerHandover(arguments: base.merging(["workflow": "plan-work-review"]) { $1 }, orchestratorIsRunning: false)
        }
    }

    @Test func theStartRulesApply() {
        #expect(throws: CommandError.invalidArguments(WorkerStartRequest.skipsPermissions)) {
            try WorkerHandover(arguments: base.merging(["mode": "bypassPermissions"]) { $1 }, orchestratorIsRunning: true)
        }
        #expect(throws: CommandError.invalidArguments("prompt is required")) {
            try WorkerHandover(arguments: base.merging(["prompt": " "]) { $1 }, orchestratorIsRunning: true)
        }
    }
}
