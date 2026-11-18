import Foundation

/// A worker that the orchestrator role owns. Its session finds its terminal again after a relaunch renumbers the tabs.
public struct OwnedWorker: Codable, Equatable, Sendable {
    public let session: SessionID
    /// The folder of the project that owns the worktree.
    public let project: String
    public let worktree: String
    public let branch: String
    public let started: Date
    public var lastMessage: String?
    public var finished: Date?
    public var workflow: String?
    public var step: String?
    public var approval: PendingApproval?
    /// Missing in a file written before workers had activity.
    public var activity: [ActivityEntry]?

    public init(
        session: SessionID, project: String, worktree: String, branch: String, started: Date, workflow: String? = nil,
    ) {
        self.session = session
        self.project = project
        self.worktree = worktree
        self.branch = branch
        self.started = started
        self.workflow = workflow
    }
}

public enum WorkerError: Error, Equatable, CustomStringConvertible {
    case capReached(Int)
    case noOrchestrator
    case notTaken(TerminalID, AgentState?)
    case didNotEnd(TerminalID)
    case keepsWork(TerminalID, [String], fetched: Bool)
    case stillWorking(TerminalID, AgentState)

    public var description: String {
        switch self {
        case let .capReached(cap):
            "the orchestrator already owns \(cap) workers, the most that Maximum workers in Settings > Orchestrator allows"
        case .noOrchestrator: "this Kelpie has no orchestrator"
        case let .notTaken(terminal, state):
            "the worker in terminal \(terminal.rawValue) is \(state?.rawValue ?? "without an agent") and its session host took nothing, see kelpie worker show"
        case let .didNotEnd(terminal): "the agent in terminal \(terminal.rawValue) did not end, so it stays a worker"
        case let .keepsWork(terminal, work, fetched):
            "the worktree of the worker in terminal \(terminal.rawValue) still holds \(work.joined(separator: ", ")), so it stays until all of it is merged"
                + (fetched ? "" : ". Kelpie could not fetch origin, so a merge on the remote may not show yet")
        case let .stillWorking(terminal, state):
            "the worker in terminal \(terminal.rawValue) is \(state.rawValue), so its task may not be over. Remove a worker only once it is idle or done"
        }
    }
}

public struct WorkerRoster: Equatable, Sendable {
    public private(set) var workers: [OwnedWorker]
    private var starting = 0

    public init(_ workers: [OwnedWorker] = []) {
        self.workers = workers
    }

    /// A start holds a place from the check to its end, so two starts in flight cannot both take the last one.
    public mutating func reserve(cap: Int) throws(WorkerError) {
        guard workers.count + starting < cap else { throw .capReached(cap) }
        starting += 1
    }

    public mutating func release() {
        starting = max(0, starting - 1)
    }

    public mutating func add(_ worker: OwnedWorker) {
        workers.append(worker)
    }

    @discardableResult
    public mutating func remove(_ session: SessionID) -> Bool {
        let before = workers.count
        workers.removeAll { $0.session == session }
        return workers.count != before
    }

    /// A transcript that gave no message keeps the one before, so show never loses what the worker last said.
    public mutating func finish(_ session: SessionID, message: String?, at date: Date) -> Bool {
        guard let index = workers.firstIndex(where: { $0.session == session }) else { return false }
        workers[index].lastMessage = message ?? workers[index].lastMessage
        workers[index].finished = date
        return true
    }

    public mutating func note(_ session: SessionID, _ entry: ActivityEntry) -> Bool {
        guard let index = workers.firstIndex(where: { $0.session == session }) else { return false }
        var activity = workers[index].activity ?? []
        activity.append(entry, keepingAtMost: ActivityEntry.limit)
        workers[index].activity = activity
        return true
    }

    public func worker(_ session: SessionID) -> OwnedWorker? {
        workers.first { $0.session == session }
    }

    public mutating func step(_ session: SessionID, to name: String) -> Bool {
        guard let index = workers.firstIndex(where: { $0.session == session }) else { return false }
        workers[index].step = name
        return true
    }

    public mutating func ask(_ session: SessionID, of terminal: TerminalID, summary: String, at date: Date) throws(CommandError) {
        let index = try index(of: session, terminal: terminal)
        guard workers[index].approval == nil else {
            throw .invalidArguments(
                "the worker in terminal \(terminal.rawValue) already waits for an approval, which only the user can grant or refuse",
            )
        }
        workers[index].approval = PendingApproval(summary: summary, raised: date)
    }

    public mutating func decide(_ session: SessionID, of terminal: TerminalID) throws(CommandError) -> PendingApproval {
        let index = try index(of: session, terminal: terminal)
        guard let approval = workers[index].approval else {
            throw .invalidArguments("the worker in terminal \(terminal.rawValue) has no pending approval")
        }
        workers[index].approval = nil
        return approval
    }

    private func index(of session: SessionID, terminal: TerminalID) throws(CommandError) -> Int {
        _ = try worker(holding: session, terminal: terminal)
        return workers.firstIndex { $0.session == session } ?? 0
    }

    /// Returns whether a worker left, so the caller saves only a change.
    public mutating func keep(sessions: Set<SessionID>) -> Bool {
        let before = workers.count
        workers.removeAll { !sessions.contains($0.session) }
        return workers.count != before
    }
}

public struct WorkerCap: Equatable, Sendable {
    public let limit: Int

    public init(values: SettingValues = SettingValues()) {
        let setting = SettingDescriptor.maxWorkers
        guard case let .number(number) = values.effective(setting.key) ?? setting.fallback else {
            limit = 4
            return
        }
        limit = Int(number)
    }
}
