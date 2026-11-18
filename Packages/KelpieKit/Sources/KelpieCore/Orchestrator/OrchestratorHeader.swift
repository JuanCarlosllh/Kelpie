/// What the header band of the orchestrator's space reports about the orchestrator and its workers.
public struct OrchestratorHeader: Equatable, Sendable {
    public let agent: AgentState?
    public let workers: Int
    public let cap: Int
    public let needsYou: Int

    public init(agent: AgentState?, rows: [WorkerRow], cap: Int) {
        self.agent = agent
        workers = rows.count
        self.cap = cap
        needsYou = rows.count { $0.group == .needsYou }
    }

    public var workersText: String {
        "\(workers) of \(cap) workers"
    }

    /// Lowering the cap keeps running workers, so they still get a slot.
    public var slots: [Bool] {
        (0 ..< max(cap, workers)).map { $0 < workers }
    }

    public var stateTitle: String {
        switch agent {
        case nil: "Not started"
        case .running: "Running"
        case .waiting: "Waiting"
        case .idle, .done: "Idle"
        }
    }
}
