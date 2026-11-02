import Foundation
import KelpieCore
import Testing

struct CloseRiskTests {
    private let tab = TerminalID(rawValue: 3)
    private let claude = AgentKind(rawValue: "claude")

    private func agents(_ state: AgentState?) -> TerminalAgents {
        var agents = TerminalAgents()
        let status = state.map { AgentStatus(kind: claude, state: $0, since: Date(timeIntervalSince1970: 0), processID: 9, agentSession: "s") }
        agents.apply(.agent(status), to: tab)
        return agents
    }

    private func foregrounds(_ name: String?) -> TerminalForegrounds {
        var foregrounds = TerminalForegrounds()
        foregrounds.apply(.foreground(name), to: tab)
        return foregrounds
    }

    /// An idle agent still holds a session the user can lose, and its process name says less than its kind.
    @Test(arguments: AgentState.allCases)
    func anOpenAgentInAnyStateIsTheRiskEvenWithAProgramInFront(state: AgentState) {
        #expect(CloseRisk.of(tab, agents: agents(state), foregrounds: foregrounds("claude")) == .agent(claude, state))
    }

    @Test func aProgramAloneIsTheRiskAndAPromptIsNone() {
        #expect(CloseRisk.of(tab, agents: agents(nil), foregrounds: foregrounds("npm")) == .program("npm"))
        #expect(CloseRisk.of(tab, agents: agents(nil), foregrounds: foregrounds(nil)) == nil)
    }

    @Test func theSummaryNamesEachProcessWithItsTerminal() {
        let risks: [(id: TerminalID, risk: CloseRisk)] = [(TerminalID(rawValue: 3), .program("sleep")), (TerminalID(rawValue: 5), .agent(claude, .idle))]

        #expect(CloseRisk.summary(risks) == "sleep in terminal 3, claude in terminal 5")
    }

    /// A script that meant to stop the program must say so, so the error tells it how.
    @Test func theRunningErrorTellsTheCallerToPassForce() {
        #expect(TerminalError.running("sleep in terminal 3").description == "still running: sleep in terminal 3, pass force=true to stop anyway")
    }
}
