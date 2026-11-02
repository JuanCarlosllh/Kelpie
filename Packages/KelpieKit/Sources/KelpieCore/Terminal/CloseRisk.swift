/// What ending a terminal would stop: an open agent in any state, or the program in front of its shell.
public enum CloseRisk: Equatable, Sendable {
    case agent(AgentKind, AgentState)
    case program(String)

    public static func of(_ id: TerminalID, agents: TerminalAgents, foregrounds: TerminalForegrounds) -> CloseRisk? {
        if let agent = agents.live[id] { return .agent(agent.kind, agent.state) }
        return foregrounds.names[id].map(CloseRisk.program)
    }

    public static func summary(_ risks: [(id: TerminalID, risk: CloseRisk)]) -> String {
        risks.map { "\($0.risk.processName) in terminal \($0.id.rawValue)" }.joined(separator: ", ")
    }

    private var processName: String {
        switch self {
        case let .agent(kind, _): kind.rawValue
        case let .program(name): name
        }
    }
}
