/// A worker is named by its terminal, as the Control Panel, `agent.answer` and `kelpie text` name its agent.
public struct WorkerSnapshot: Codable, Sendable, Equatable {
    public let terminal: TerminalID
    public let project: String
    public let worktree: String
    public let branch: String
    /// Nil until the agent reports, and after it quits.
    public let agent: AgentState?

    public init(terminal: TerminalID, project: String, worktree: String, branch: String, agent: AgentState?) {
        self.terminal = terminal
        self.project = project
        self.worktree = worktree
        self.branch = branch
        self.agent = agent
    }
}
