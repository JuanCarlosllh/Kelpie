/// A worker is named by its terminal, as the Control Panel, `agent.answer` and `kelpie text` name its agent.
public struct WorkerSnapshot: Codable, Sendable, Equatable {
    public let terminal: TerminalID
    public let project: String
    public let worktree: String
    public let branch: String
    /// Nil until the agent reports, and after it quits.
    public let agent: AgentState?
    /// When the agent entered its state, as ISO 8601 text.
    public let since: String?
    public let workflow: String?
    public let step: String?
    /// The first line of what the worker said at the end of its last finished turn.
    public let lastMessageLine: String?
    /// The summary of the approval that waits for the user.
    public let approval: String?

    public init(
        terminal: TerminalID, project: String, worktree: String, branch: String, agent: AgentState?, since: String? = nil,
        workflow: String? = nil, step: String? = nil, lastMessageLine: String? = nil, approval: String? = nil,
    ) {
        self.terminal = terminal
        self.project = project
        self.worktree = worktree
        self.branch = branch
        self.agent = agent
        self.since = since
        self.workflow = workflow
        self.step = step
        self.lastMessageLine = lastMessageLine
        self.approval = approval
    }
}
