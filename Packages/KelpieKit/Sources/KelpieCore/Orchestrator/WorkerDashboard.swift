import Foundation

/// Needs you means the agent waits on the user, an approval does, or the worker stalled.
/// Idle, done and a worker without an agent need nothing, so they count as done.
public enum WorkerGroup: String, CaseIterable, Sendable {
    case needsYou, running, done

    public init(agent: AgentState?, approval: PendingApproval? = nil, stalled: Bool = false) {
        if approval != nil || stalled {
            self = .needsYou
            return
        }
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

public struct WorkerRow: Equatable, Sendable, Identifiable {
    public let worker: WorkerSnapshot
    public let since: Date?
    public let approval: PendingApproval?
    /// The question or permission prompt the worker's agent waits on, answered from its row and its preview.
    public let waitingOn: AgentDetail?
    /// When the worker stalled, as `WorkerStall` decides.
    public let stalled: Date?
    /// The pull requests of the worker's task with what their chips show, by number.
    public let pullRequests: [PullRequest]
    /// The companion space of each pull request that a companion opened, by the pull request's ID.
    public let pullRequestSpaces: [String: Space]

    public init(
        worker: WorkerSnapshot, since: Date?, approval: PendingApproval? = nil, waitingOn: AgentDetail? = nil, stalled: Date? = nil,
        pullRequests: [PullRequest] = [], pullRequestSpaces: [String: Space] = [:],
    ) {
        self.worker = worker
        self.since = since
        self.approval = approval
        self.waitingOn = waitingOn
        self.stalled = stalled
        self.pullRequests = pullRequests
        self.pullRequestSpaces = pullRequestSpaces
    }

    public var id: TerminalID {
        worker.terminal
    }

    public var group: WorkerGroup {
        WorkerGroup(agent: worker.agent, approval: approval, stalled: stalled != nil)
    }

    /// A row that needs you waits since the earliest of its approval, its waiting agent and its stall.
    var order: Date {
        guard group == .needsYou else { return since ?? .distantPast }
        let waiting = worker.agent == .waiting ? since : nil
        return [waiting, approval?.raised, stalled].compactMap(\.self).min() ?? .distantPast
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
                let (earlier, later) = (first.order, second.order)
                guard earlier != later else { return first.id < second.id }
                return group == .needsYou ? earlier < later : earlier > later
            }
            return members.isEmpty ? nil : WorkerRowGroup(group: group, rows: members)
        }
    }
}
