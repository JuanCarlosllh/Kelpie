/// The Control Panel board as `state` reports it, so scripts and tests can check where each agent sits.
public struct ControlPanelSnapshot: Codable, Sendable, Equatable {
    public let isShown: Bool
    public let query: String
    public let hidden: [ProjectID]
    public let lanes: BoardLanes
    public let board: [Lane]

    public struct Lane: Codable, Sendable, Equatable {
        public let project: ProjectID?
        public let columns: [Column]
    }

    public struct Column: Codable, Sendable, Equatable {
        public let state: AgentState
        public let terminals: [TerminalID]
    }

    public init(isShown: Bool, filter: BoardFilter, lanes: BoardLanes, board: [BoardLane]) {
        self.isShown = isShown
        query = filter.query
        hidden = filter.hidden.sorted { $0.rawValue < $1.rawValue }
        self.lanes = lanes
        self.board = board.map { lane in
            Lane(project: lane.project, columns: lane.columns.map { Column(state: $0.state, terminals: $0.cards.map(\.terminal)) })
        }
    }
}
