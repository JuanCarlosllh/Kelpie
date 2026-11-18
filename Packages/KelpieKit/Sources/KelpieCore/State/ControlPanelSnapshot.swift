/// The Control Panel board as `state` reports it, so scripts and tests can check where each agent sits.
public struct ControlPanelSnapshot: Codable, Sendable, Equatable {
    public let isShown: Bool
    public let query: String
    public let hidden: [ProjectID]
    public let lanes: BoardLanes
    public let board: [Lane]
    /// What the title bar badge counts: waiting agents and pending approvals.
    public let waiting: Int

    public struct Lane: Codable, Sendable, Equatable {
        public let project: ProjectID?
        /// True only for the orchestrator's lane, missing otherwise.
        public var orchestrator: Bool?
        public let columns: [Column]
    }

    public struct Column: Codable, Sendable, Equatable {
        public let state: AgentState
        public let terminals: [TerminalID]
    }

    public init(isShown: Bool, filter: BoardFilter, lanes: BoardLanes, board: [BoardLane], waiting: Int = 0) {
        self.isShown = isShown
        self.waiting = waiting
        query = filter.query
        hidden = filter.hidden.sorted { $0.rawValue < $1.rawValue }
        self.lanes = lanes
        self.board = board.map { lane in
            Lane(
                project: lane.project, orchestrator: lane.isOrchestrator ? true : nil,
                columns: lane.columns.map { Column(state: $0.state, terminals: $0.cards.map(\.terminal)) },
            )
        }
    }
}
