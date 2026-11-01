import Foundation

public struct AgentKind: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// Ordered by urgency, so `max()` gives the state a summary shows.
public enum AgentState: String, Codable, Sendable, CaseIterable, Comparable {
    case idle, done, running, waiting

    public static func < (lhs: AgentState, rhs: AgentState) -> Bool {
        allCases.firstIndex(of: lhs) ?? 0 < allCases.firstIndex(of: rhs) ?? 0
    }
}

/// `working` never ends a wait, and `settled` only ends a turn that is still running.
public enum AgentChange: String, Codable, Sendable {
    case idle, running, working, waiting, settled, done, ended
}

public struct AgentReport: Codable, Equatable, Sendable {
    public let kind: AgentKind
    public let agentSession: String
    public let processID: Int32
    public let change: AgentChange

    public init(kind: AgentKind, agentSession: String, processID: Int32, change: AgentChange) {
        self.kind = kind
        self.agentSession = agentSession
        self.processID = processID
        self.change = change
    }
}

public struct AgentStatus: Codable, Equatable, Sendable {
    public let kind: AgentKind
    public let state: AgentState
    public let since: Date
    public let processID: Int32
    public let agentSession: String

    public init(kind: AgentKind, state: AgentState, since: Date, processID: Int32, agentSession: String) {
        self.kind = kind
        self.state = state
        self.since = since
        self.processID = processID
        self.agentSession = agentSession
    }
}

public enum AgentUpdate: Equatable, Sendable {
    /// What the host says: its agent, or none.
    case reported(AgentStatus?)
    /// The host went away, so its agent can still be resumed.
    case lost
}

public extension AgentStatus {
    static func after(_ report: AgentReport, current: AgentStatus?, now: Date) -> AgentStatus? {
        if let current, current.processID != report.processID { return current }
        let state: AgentState? = switch report.change {
        case .ended: nil
        case .working: current?.state == .waiting ? .waiting : .running
        case .settled: current?.state == .running ? .done : current?.state
        case .idle, .running, .waiting, .done: AgentState(rawValue: report.change.rawValue)
        }
        guard let state else { return report.change == .ended && current?.agentSession == report.agentSession ? nil : current }
        if let current, current.agentSession == report.agentSession, current.state == state { return current }
        return AgentStatus(kind: report.kind, state: state, since: now, processID: report.processID, agentSession: report.agentSession)
    }

    /// Escape or Ctrl-C interrupts a turn or cancels a dialog, and Return or a typed key answers a dialog.
    func afterInput(_ bytes: [UInt8], now: Date) -> AgentStatus {
        let next: AgentState? = switch (AgentKey(bytes), state) {
        case (.interrupt, .running), (.interrupt, .waiting): .idle
        case (.answer, .waiting): .running
        default: nil
        }
        guard let next else { return self }
        return AgentStatus(kind: kind, state: next, since: now, processID: processID, agentSession: agentSession)
    }
}

/// One agent behind Kelpie's generic status pipeline: how a terminal installs it, and how its raw events read.
public protocol AgentIntegration: Sendable {
    var kind: AgentKind { get }
    func environment(resources: String, inherited: [String: String]) -> [String: String]
    func report(arguments: [String], input: Data) -> AgentReport?
}
