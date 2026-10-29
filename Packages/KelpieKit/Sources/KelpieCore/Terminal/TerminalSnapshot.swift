public struct TerminalSnapshot: Codable, Sendable, Equatable {
    public let id: TerminalID
    public let project: ProjectID?
    public let title: String
    public let workingDirectory: String
    public let exitCode: UInt32?
    public let isFocused: Bool
    public let pane: PaneID?
    public let worktree: String?

    public init(
        id: TerminalID,
        project: ProjectID?,
        title: String,
        workingDirectory: String,
        exitCode: UInt32?,
        isFocused: Bool,
        pane: PaneID? = nil,
        worktree: String? = nil,
    ) {
        self.id = id
        self.project = project
        self.title = title
        self.workingDirectory = workingDirectory
        self.exitCode = exitCode
        self.isFocused = isFocused
        self.pane = pane
        self.worktree = worktree
    }
}
