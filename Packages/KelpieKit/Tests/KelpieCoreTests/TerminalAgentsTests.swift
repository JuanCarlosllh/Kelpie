import Foundation
import KelpieCore
import Testing

struct TerminalAgentsTests {
    private let tab = TerminalID(rawValue: 4)
    private let claude = AgentKind(rawValue: "claude")

    private func status(session: String = "one", options: [String]? = ["--chrome"]) -> AgentStatus {
        AgentStatus(
            kind: claude, state: .running, since: Date(timeIntervalSince1970: 0), processID: 10,
            agentSession: session, folder: "/work/app", options: options,
        )
    }

    private func reported(_ status: AgentStatus?) -> TerminalAgents {
        var agents = TerminalAgents()
        agents.apply(.agent(status), to: tab)
        return agents
    }

    @Test func aReportedAgentIsLiveAndCanBeResumed() {
        let agents = reported(status())

        #expect(agents.live[tab] == status())
        #expect(agents.resumable[tab] == SavedAgent(kind: claude, session: "one", folder: "/work/app", options: ["--chrome"]))
    }

    /// `/clear` gives the agent a new session, and a resume must open that one.
    @Test func aNewSessionReplacesTheResumePoint() {
        var agents = reported(status())

        agents.apply(.agent(status(session: "two")), to: tab)

        #expect(agents.resumable[tab]?.session == "two")
    }

    /// A print run and an agent from an older reporter carry no flags, so they show but are not resumed.
    @Test func anAgentWithoutFlagsIsLiveButNotResumable() {
        let agents = reported(status(options: nil))

        #expect(agents.live[tab] != nil)
        #expect(agents.resumable[tab] == nil)
    }

    /// The user quit the agent, so the tab comes back as a plain shell.
    @Test func anAgentThatEndsLeavesNothingToResume() {
        var agents = reported(status())

        agents.apply(.agent(nil), to: tab)

        #expect(agents == TerminalAgents())
    }

    /// A shutdown ends the host, and the agent must still come back on the next launch.
    @Test func aLostHostKeepsTheResumePoint() {
        var agents = reported(status())

        agents.apply(.lost, to: tab)

        #expect(agents.live[tab] == nil)
        #expect(agents.resumable[tab]?.session == "one")
    }

    @Test func aForegroundReportLeavesTheAgent() {
        var agents = reported(status())

        agents.apply(.foreground("npm"), to: tab)

        #expect(agents == reported(status()))
    }

    @Test func aClosedTabForgetsBoth() {
        var agents = reported(status())

        agents.forget(tab)

        #expect(agents == TerminalAgents())
    }
}
