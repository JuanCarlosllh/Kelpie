public struct TerminalSnapshot: Codable, Sendable, Equatable {
    public let id: TerminalID
    public let project: ProjectID?
    public let title: String
    public let workingDirectory: String
    public let exitCode: UInt32?
    public let isFocused: Bool
    public let pane: PaneID?
    public let worktree: String?
    public let hasActivity: Bool
    public let session: SessionID?
    public let agent: AgentStatus?
    public let foreground: String?
    /// What the tab shows now, its conversation only while Claude Code runs there.
    public var view: TabMode?
    /// How many items the conversation holds while it shows, so a script sees a reply arrive.
    public var conversationItems: Int?

    public init(
        id: TerminalID,
        project: ProjectID?,
        title: String,
        workingDirectory: String,
        exitCode: UInt32?,
        isFocused: Bool,
        hasActivity: Bool = false,
        pane: PaneID? = nil,
        worktree: String? = nil,
        session: SessionID? = nil,
        agent: AgentStatus? = nil,
        foreground: String? = nil,
    ) {
        self.id = id
        self.project = project
        self.title = title
        self.workingDirectory = workingDirectory
        self.exitCode = exitCode
        self.isFocused = isFocused
        self.hasActivity = hasActivity
        self.pane = pane
        self.worktree = worktree
        self.session = session
        self.agent = agent
        self.foreground = foreground
    }
}
