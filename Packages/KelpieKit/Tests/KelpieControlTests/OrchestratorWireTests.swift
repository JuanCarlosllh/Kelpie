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

    /// The orchestrator sees every agent's state, but never what the user or an agent that is not its worker wrote.
    @Test func anAgentIsListedByItsStateWithoutItsPromptOrQuestion() throws {
        let status = AgentStatus(
            kind: AgentKind(rawValue: "claude"), state: .waiting, since: Date(timeIntervalSince1970: 1_762_850_000), processID: 10, agentSession: "s1",
            detail: AgentDetail(prompt: "my secret plan", question: "Ship it?", choices: AgentChoices(kind: .question, labels: ["Yes", "No"])),
        )
        let agents = [
            AgentListing(terminal: TerminalID(rawValue: 3), project: "app", branch: "main", status: status, worker: false),
            AgentListing(terminal: TerminalID(rawValue: 9), project: "Scratchpad", branch: nil, status: status, worker: true),
        ]
        let response = ControlResponse.answered(id: "agent.list", output: .agents(agents))

        let line = try LineCodec.encode(response)
        let text = try #require(String(bytes: line, encoding: .utf8))

        #expect(text.contains(#"{"agent":"waiting","branch":"main","project":"app","since":"2025-11-11T08:33:20Z","terminal":3,"worker":false}"#))
        #expect(text.contains(#"{"agent":"waiting","project":"Scratchpad","since":"2025-11-11T08:33:20Z","terminal":9,"worker":true}"#))
        #expect(!text.contains("secret") && !text.contains("Ship it") && !text.contains("Yes"))
        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    @Test func aProjectIsListedWithItsRemoteWhenItHasOne() throws {
        let projects = [
            ProjectListing(name: "app", folder: "/code/app", remote: "git@github.com:acme/app.git"),
            ProjectListing(name: "notes", folder: "/code/notes", remote: nil),
        ]
        let response = ControlResponse.answered(id: "project.list", output: .projects(projects))

        let line = try LineCodec.encode(response)
        let text = try #require(String(bytes: line, encoding: .utf8))

        #expect(text.contains(#"{"folder":"/code/app","name":"app","remote":"git@github.com:acme/app.git"}"#))
        #expect(text.contains(#"{"folder":"/code/notes","name":"notes"}"#))
        #expect(try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes) == response)
    }

    /// The orchestrator may only ask. Cloning and refusing are the user's, as granting an approval is.
    @Test func theOrchestratorListsProjectsAndAsksToCloneButNeverClones() {
        #expect(CommandDescriptor.orchestration.contains(.listProjects))
        #expect(CommandDescriptor.orchestration.contains(.requestClone))
        #expect(!CommandDescriptor.orchestration.contains(.cloneProject))
        #expect(!CommandDescriptor.orchestration.contains(.refuseClone))
    }

    @Test func theOrchestratorsSocketListsEveryAgent() {
        #expect(CommandDescriptor.orchestration.contains(.listAgents))
        #expect(CommandDescriptor.listAgents.id == "agent.list")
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
