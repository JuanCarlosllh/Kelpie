/// The agent each tab shows now, and the one it resumes when its host is gone.
public struct TerminalAgents: Equatable, Sendable {
    public private(set) var live: [TerminalID: AgentStatus] = [:]
    public private(set) var resumable: [TerminalID: SavedAgent] = [:]

    public init() {}

    /// A lost host clears only the live agent: a shutdown ends hosts, and their agents must come back.
    public mutating func apply(_ update: SessionUpdate, to id: TerminalID) {
        switch update {
        case let .agent(status):
            live[id] = status
            resumable[id] = status.flatMap { status in
                status.options.map { SavedAgent(kind: status.kind, session: status.agentSession, folder: status.folder, options: $0) }
            }
        case .lost:
            live[id] = nil
        case .foreground:
            break
        }
    }

    public mutating func forget(_ id: TerminalID) {
        live[id] = nil
        resumable[id] = nil
    }
}
