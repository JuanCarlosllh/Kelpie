import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

struct OrchestratorWireTests {
    /// Scripts tell the orchestrator's terminals from the Scratchpad's by this list, because both have no project.
    @Test func stateReportsTheOrchestratorItsFolderSocketAndTerminals() throws {
        var snapshot = AppSnapshot(version: "1", windows: [])
        snapshot.orchestrator = OrchestratorSnapshot(isSelected: true, folder: "/o", socket: "/o.sock", terminals: [TerminalID(rawValue: 4)])

        let text = try #require(String(bytes: LineCodec.encode(snapshot), encoding: .utf8))

        #expect(text.contains(#""orchestrator":{"folder":"/o","isSelected":true,"pendingApprovals":0,"socket":"/o.sock","terminals":[4],"workers":[]}"#))
    }

    @Test func aWorkerIsNamedByItsTerminalWithItsProjectWorktreeBranchAndAgentState() throws {
        let worker = WorkerSnapshot(terminal: TerminalID(rawValue: 7), project: "app", worktree: "/w/app/acme-1", branch: "ACME-1/fix", agent: .waiting)
        let response = ControlResponse.answered(id: "worker.start", output: .worker(worker))

        let line = try LineCodec.encode(response)
        let text = try #require(String(bytes: line, encoding: .utf8))

        #expect(text.contains(#"{"agent":"waiting","branch":"ACME-1/fix","project":"app","terminal":7,"worktree":"/w/app/acme-1"}"#))
        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    @Test func aQuestionCarriesItsTextOptionsAndWait() throws {
        let question = WorkerQuestion(terminal: TerminalID(rawValue: 7), question: "Which?", options: ["A", "B"], wait: 1_762_850_000_123)
        let response = ControlResponse.answered(id: "worker.questions", output: .workerQuestions([question]))

        let line = try LineCodec.encode(response)
        let text = try #require(String(bytes: line, encoding: .utf8))

        #expect(text.contains(#"[{"options":["A","B"],"question":"Which?","terminal":7,"wait":1762850000123}]"#))
        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    @Test func aWorkflowWithoutADescriptionLeavesItOut() throws {
        let workflows = [Workflow(name: "review-loop", description: "Plan, then review."), Workflow(name: "bare", description: nil)]
        let response = ControlResponse.answered(id: "worker.workflows", output: .workflows(workflows))

        let line = try LineCodec.encode(response)
        let text = try #require(String(bytes: line, encoding: .utf8))

        #expect(text.contains(#"[{"description":"Plan, then review.","name":"review-loop"},{"name":"bare"}]"#))
        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    @Test(arguments: [
        ControlResponse.events(events: [WorkerEvent(.turnFinished, terminal: TerminalID(rawValue: 7), details: ["note": "a b"])]),
        .events(events: []),
    ])
    func eventsSurviveTheWire(_ response: ControlResponse) throws {
        let line = try LineCodec.encode(response)

        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    @Test func waitIsItsOwnRequest() throws {
        let line = try LineCodec.encode(ControlRequest.wait)

        #expect(String(bytes: line, encoding: .utf8) == "{\"wait\":{}}\n")
        #expect(try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes) == .wait)
    }
}
