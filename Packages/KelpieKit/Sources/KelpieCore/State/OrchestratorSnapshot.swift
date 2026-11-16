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
    /// activity or terminal while a worker shows.
    public var previewTab: String?
    /// True while the preview shows the orchestrator's own activity, missing otherwise.
    public var previewsOrchestrator: Bool?
    /// conversation or terminal, what the middle of the space shows.
    public var view: String?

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
