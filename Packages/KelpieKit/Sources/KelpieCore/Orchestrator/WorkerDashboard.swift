import Foundation

/// Needs you means the agent waits on the user. Idle, done and a worker without an agent need nothing, so they count as done.
public enum WorkerGroup: String, CaseIterable, Sendable {
    case needsYou, running, done

    public init(agent: AgentState?) {
        switch agent {
        case .waiting: self = .needsYou
        case .running: self = .running
        case .done, .idle, nil: self = .done
        }
    }

    public var title: String {
        switch self {
        case .needsYou: "Needs You"
        case .running: "Running"
        case .done: "Done"
        }
    }
}

/// One worker on the orchestrator's dashboard.
public struct WorkerRow: Equatable, Sendable, Identifiable {
    public let worker: WorkerSnapshot
    /// When the agent entered its state, for the time in state.
    public let since: Date?

    public init(worker: WorkerSnapshot, since: Date?) {
        self.worker = worker
        self.since = since
    }

    public var id: TerminalID {
        worker.terminal
    }

    public var group: WorkerGroup {
        WorkerGroup(agent: worker.agent)
    }
}

public struct WorkerRowGroup: Equatable, Sendable, Identifiable {
    public let group: WorkerGroup
    public let rows: [WorkerRow]

    public var id: WorkerGroup {
        group
    }
}

public enum WorkerDashboard {
    /// As on the Control Panel, the longest wait comes first, and in the other groups the latest change.
    public static func groups(of rows: [WorkerRow]) -> [WorkerRowGroup] {
        WorkerGroup.allCases.compactMap { group in
            let members = rows.filter { $0.group == group }.sorted { first, second in
                let (earlier, later) = (first.since ?? .distantPast, second.since ?? .distantPast)
                guard earlier != later else { return first.id < second.id }
                return group == .needsYou ? earlier < later : earlier > later
            }
            return members.isEmpty ? nil : WorkerRowGroup(group: group, rows: members)
        }
    }
}
