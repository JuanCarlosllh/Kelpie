import Foundation

/// A subagent an agent started with a tool call, which names it until a background launch gives its own ID.
public struct Subagent: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let type: String?
    public let task: String?
    public let agent: String?
    public let isRunning: Bool

    public init(id: String, type: String? = nil, task: String? = nil, agent: String? = nil, isRunning: Bool = true) {
        self.id = id
        self.type = AgentDetail.clipped(type)
        self.task = AgentDetail.clipped(task)
        self.agent = agent
        self.isRunning = isRunning
    }

    var finished: Subagent {
        Subagent(id: id, type: type, task: task, agent: agent, isRunning: false)
    }

    func launched(as agent: String) -> Subagent {
        Subagent(id: id, type: type, task: task, agent: agent, isRunning: isRunning)
    }

    var resumed: Subagent {
        Subagent(id: id, type: type, task: task, agent: agent)
    }

    /// A skill that runs in a subagent of its own has no subagent type to show.
    public static let skillType = "skill"

    /// Such as "/kit:analyze KEL-1", as Claude Code describes a forked skill.
    public static func skillTask(_ skill: String?, arguments: String?) -> String {
        ["/" + (skill ?? skillType), arguments].compactMap(\.self).joined(separator: " ")
    }

    /// Such as "2 of 3 subagents running", or "8 of 12 running" without the noun when space is short.
    public static func summary(of subagents: [Subagent], noun: Bool = true) -> String {
        let running = subagents.count(where: \.isRunning)
        let name = !noun ? "" : subagents.count == 1 ? " subagent" : " subagents"
        if running == 0 { return "\(subagents.count)\(name)" }
        return running == subagents.count ? "\(running)\(name) running" : "\(running) of \(subagents.count)\(name) running"
    }
}

/// A foreground subagent ends with its tool call. A background one returns its ID at once and ends with its stop event.
public enum SubagentChange: Codable, Equatable, Sendable {
    case started(Subagent)
    /// A subagent reported its own start. A call that still waits for its subagent's ID already lists it, so nothing is added then.
    case spawned(Subagent)
    case launched(call: String, agent: String)
    case finished(call: String)
    case stopped(agent: String)
}

public extension AgentStatus {
    /// Background subagents run on after the turn ends, so the board, the sidebar and the tab show their agent as working.
    var shownState: AgentState {
        guard state == .done || state == .idle, detail.subagents.contains(where: \.isRunning) else { return state }
        return .running
    }
}

public extension AgentDetail {
    static let subagentLimit = 32

    /// Past the limit the oldest finished subagents go first, so a running one is only dropped when all of them run.
    func applying(_ change: SubagentChange?) -> AgentDetail {
        guard let change else { return self }
        var list = subagents
        switch change {
        case let .started(subagent):
            list.removeAll { $0.id == subagent.id || ($0.agent != nil && $0.agent == subagent.agent) }
            list = Self.listing(subagent, in: list)
        case let .spawned(subagent):
            if list.contains(where: { $0.agent == subagent.agent }) {
                list = list.map { $0.agent == subagent.agent ? $0.resumed : $0 }
            } else if !list.contains(where: { $0.isRunning && $0.agent == nil }) {
                list = Self.listing(subagent, in: list)
            }
        case let .launched(call, agent): list = list.map { $0.id == call ? $0.launched(as: agent) : $0 }
        case let .finished(call): list = list.map { $0.id == call ? $0.finished : $0 }
        case let .stopped(agent): list = list.map { $0.agent == agent ? $0.finished : $0 }
        }
        return with(subagents: list)
    }

    private static func listing(_ subagent: Subagent, in subagents: [Subagent]) -> [Subagent] {
        var list = subagents + [subagent]
        while list.count > subagentLimit, let oldest = list.firstIndex(where: { !$0.isRunning }) {
            list.remove(at: oldest)
        }
        return Array(list.suffix(subagentLimit))
    }

    /// A turn that ends has no foreground subagent left, while a background one keeps running into the next turn.
    internal func subagents(in state: AgentState) -> [Subagent] {
        guard state == .done || state == .idle else { return subagents }
        return subagents.map { $0.isRunning && $0.agent == nil ? $0.finished : $0 }
    }

    internal func with(subagents: [Subagent]) -> AgentDetail {
        AgentDetail(
            prompt: prompt,
            tool: tool,
            target: target,
            question: question,
            choices: choices,
            toolUse: toolUse,
            asking: asking,
            toolAt: toolAt,
            subagents: subagents,
            edited: edited,
        )
    }
}
