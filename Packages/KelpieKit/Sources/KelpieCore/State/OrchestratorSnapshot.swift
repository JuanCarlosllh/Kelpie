public struct OrchestratorSnapshot: Codable, Sendable, Equatable {
    public let isSelected: Bool
    public let folder: String
    public let socket: String
    public let terminals: [TerminalID]
    /// What `worker.list` answers, for scripts on the main socket.
    public let workers: [WorkerSnapshot]
    public let pendingApprovals: Int
    /// The worker terminal that the preview shows, missing while it shows none.
    public var preview: TerminalID?

    public init(
        isSelected: Bool, folder: String, socket: String, terminals: [TerminalID], workers: [WorkerSnapshot] = [], pendingApprovals: Int = 0,
    ) {
        self.isSelected = isSelected
        self.folder = folder
        self.socket = socket
        self.terminals = terminals
        self.workers = workers
        self.pendingApprovals = pendingApprovals
    }
}
