import Foundation

/// What the orchestrator does to a worker's agent through its host, for the state the app saw at `since`.
public struct AgentSteer: Codable, Equatable, Sendable {
    public enum Action: Codable, Equatable, Sendable {
        case send(String)
        /// The user's own message to the orchestrator, which queues while a turn runs.
        case type(String)
        case interrupt
        case stop
    }

    public let agentSession: String
    public let since: Date
    public let action: Action

    public init(agentSession: String, since: Date, action: Action) {
        self.agentSession = agentSession
        self.since = since
        self.action = action
    }

    public static func send(_ text: String, to status: AgentStatus?, of terminal: TerminalID) throws(CommandError) -> AgentSteer {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw .invalidArguments("text is required") }
        guard let status else { throw .invalidArguments("the worker in terminal \(terminal.rawValue) has no agent") }
        guard status.state == .idle || status.state == .done else {
            let state = status.state.rawValue
            throw .invalidArguments("the worker in terminal \(terminal.rawValue) is \(state), so interrupt it first or wait until it is done")
        }
        return AgentSteer(agentSession: status.agentSession, since: status.since, action: .send(text))
    }

    /// Text typed while a prompt waits would answer it, so only a waiting agent refuses it.
    public static func type(_ text: String, to status: AgentStatus?, named who: String = "the orchestrator") throws(CommandError) -> AgentSteer {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw .invalidArguments("text is required") }
        guard let status else { throw .invalidArguments("\(who) has not started") }
        guard status.state != .waiting else {
            throw .invalidArguments("\(who) waits on a prompt, so answer it first, or switch to its terminal")
        }
        return AgentSteer(agentSession: status.agentSession, since: status.since, action: .type(text))
    }

    /// Only between turns, so the compaction never queues behind a turn that keeps filling the context.
    public static func compact(focus: String = "", to status: AgentStatus?, named who: String = "the orchestrator") throws(CommandError) -> AgentSteer {
        guard let status else { throw .invalidArguments("\(who) has not started") }
        guard status.state == .idle || status.state == .done else {
            throw .invalidArguments("\(who) is \(status.state.rawValue), so compact once its turn ends")
        }
        let focus = focus.trimmingCharacters(in: .whitespacesAndNewlines)
        return AgentSteer(agentSession: status.agentSession, since: status.since, action: .type(focus.isEmpty ? "/compact" : "/compact \(focus)"))
    }

    /// Nil when no turn runs, so an interrupt before a send never fails on a turn that just ended.
    public static func interrupt(_ status: AgentStatus?) -> AgentSteer? {
        guard let status, status.state == .running || status.state == .waiting else { return nil }
        return AgentSteer(agentSession: status.agentSession, since: status.since, action: .interrupt)
    }

    public static func stop(_ status: AgentStatus?) -> AgentSteer? {
        status.map { AgentSteer(agentSession: $0.agentSession, since: $0.since, action: .stop) }
    }
}

public extension AgentStatus {
    /// Nil when the host must drop the steer. Text goes only into the same idle or done state the app saw, so it never lands in a turn.
    func after(_ steer: AgentSteer, now: Date) -> AgentStatus? {
        guard agentSession == steer.agentSession else { return nil }
        switch steer.action {
        case .send:
            guard state == .idle || state == .done, abs(since.timeIntervalSince(steer.since)) < 0.001 else { return nil }
            return moved(to: .running, now: now)
        case .type:
            return state == .waiting ? nil : self
        case .interrupt:
            guard state == .running || state == .waiting else { return nil }
            return moved(to: .idle, now: now)
        case .stop:
            return self
        }
    }

    private func moved(to next: AgentState, now: Date) -> AgentStatus {
        AgentStatus(
            kind: kind,
            state: next,
            since: now,
            processID: processID,
            agentSession: agentSession,
            folder: folder,
            options: options,
            detail: detail.kept(in: next),
            started: started,
        )
    }
}
