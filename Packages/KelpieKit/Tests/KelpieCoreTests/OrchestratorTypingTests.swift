import Foundation
import KelpieCore
import Testing

/// The user types into the orchestrator through the conversation, also while it works, as Claude Code queues typed text.
struct OrchestratorTypingTests {
    private let since = Date(timeIntervalSince1970: 1000)
    private let now = Date(timeIntervalSince1970: 2000)

    private func agent(_ state: AgentState) -> AgentStatus {
        AgentStatus(kind: AgentKind(rawValue: "claude"), state: state, since: since, processID: 10, agentSession: "one")
    }

    @Test(arguments: [AgentState.idle, .done, .running])
    func textQueuesWhateverTheOrchestratorDoesButWait(state: AgentState) throws {
        let steer = try AgentSteer.type("next", to: agent(state))

        #expect(steer.action == .type("next"))
        #expect(agent(state).after(steer, now: now) == agent(state))
    }

    @Test func aWaitingOrchestratorTakesNoTextBecauseItWouldAnswerItsPrompt() {
        #expect(throws: CommandError.self) { try AgentSteer.type("next", to: agent(.waiting)) }
        let steer = AgentSteer(agentSession: "one", since: since, action: .type("next"))
        #expect(agent(.waiting).after(steer, now: now) == nil)
    }

    @Test func blankTextOrNoAgentIsRefused() {
        #expect(throws: CommandError.self) { try AgentSteer.type("  ", to: agent(.idle)) }
        #expect(throws: CommandError.self) { try AgentSteer.type("next", to: nil) }
    }

    @Test(arguments: [AgentState.idle, .done])
    func compactingTypesTheCommandBetweenTurns(state: AgentState) throws {
        #expect(try AgentSteer.compact(to: agent(state)).action == .type("/compact"))
        #expect(try AgentSteer.compact(focus: " the open PRs ", to: agent(state)).action == .type("/compact the open PRs"))
    }

    @Test(arguments: [AgentState.running, .waiting])
    func compactingWaitsUntilTheTurnEnds(state: AgentState) {
        #expect(throws: CommandError.self) { try AgentSteer.compact(to: agent(state)) }
        #expect(throws: CommandError.self) { try AgentSteer.compact(to: nil) }
    }

    @Test func anotherSessionDropsTheText() {
        let steer = AgentSteer(agentSession: "two", since: since, action: .type("next"))
        #expect(agent(.idle).after(steer, now: now) == nil)
    }
}
