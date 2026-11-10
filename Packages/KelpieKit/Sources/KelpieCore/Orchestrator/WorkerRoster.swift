import Foundation

/// A worker that the orchestrator role owns. Its session finds its terminal again after a relaunch renumbers the tabs.
public struct OwnedWorker: Codable, Equatable, Sendable {
    public let session: SessionID
    /// The folder of the project that owns the worktree.
    public let project: String
    public let worktree: String
    public let branch: String
    public let started: Date

    public init(session: SessionID, project: String, worktree: String, branch: String, started: Date) {
        self.session = session
        self.project = project
        self.worktree = worktree
        self.branch = branch
        self.started = started
    }
}

public enum WorkerError: Error, Equatable, CustomStringConvertible {
    case capReached(Int)
    case noOrchestrator

    public var description: String {
        switch self {
        case let .capReached(cap):
            "the orchestrator already owns \(cap) workers, the most that Maximum workers in Settings > Orchestrator allows"
        case .noOrchestrator: "this Kelpie has no orchestrator"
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
