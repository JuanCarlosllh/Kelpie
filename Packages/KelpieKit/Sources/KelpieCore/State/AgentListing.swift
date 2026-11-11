import Foundation

/// The orchestrator sees the state of every agent, so a listing carries no prompt or question text.
public struct AgentListing: Codable, Sendable, Equatable {
    public let terminal: TerminalID
    public let project: String
    public let branch: String?
    public let agent: AgentState
    /// When the agent entered its state, as ISO 8601 text.
    public let since: String
    public let worker: Bool

    public init(terminal: TerminalID, project: String, branch: String?, status: AgentStatus, worker: Bool) {
        self.terminal = terminal
        self.project = project
        self.branch = branch
        agent = status.state
        since = status.since.formatted(.iso8601)
        self.worker = worker
    }
}
