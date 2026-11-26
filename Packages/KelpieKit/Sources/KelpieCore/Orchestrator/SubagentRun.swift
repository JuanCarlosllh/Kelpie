import Foundation

/// A subagent of the orchestrator as its transcript records it, named by the id of the tool call that launched it, as `Subagent` is.
public struct SubagentRun: Equatable, Sendable, Identifiable {
    public enum State: String, Sendable {
        case running, finished, failed, stopped
    }

    public let id: String
    public let description: String
    public let kind: String
    public let started: Date?
    /// Set for a forked skill, whose files and later notices name only its agent.
    public let agent: String?
    public internal(set) var state = State.running
    public internal(set) var ended: Date?
    public internal(set) var result: String?
    /// The tool the subagent runs now, such as "Read · WorkerFile.swift", read from its own transcript.
    public var step: String?

    public init(id: String, description: String, kind: String, started: Date?, agent: String? = nil) {
        self.id = id
        self.description = description
        self.kind = kind
        self.started = started
        self.agent = agent
    }

    /// The names its own files may know it by.
    public var keys: [String] {
        [id] + [agent].compactMap(\.self)
    }

    public var isRunning: Bool {
        state == .running
    }

    mutating func end(_ state: State, at date: Date?, result: String?) {
        self.state = state
        ended = date
        step = nil
        if let result = result?.trimmingCharacters(in: .whitespacesAndNewlines), !result.isEmpty { self.result = result }
    }

    /// Claude Code tells the orchestrator in a user line that a background subagent ended.
    struct Notice: Equatable {
        let toolUse: String?
        let agent: String?
        let state: State
        let result: String?
    }

    static func notices(in text: String) -> [Notice] {
        text.components(separatedBy: "<task-notification>").dropFirst().compactMap { part in
            let toolUse = tag("tool-use-id", in: part), agent = tag("task-id", in: part)
            guard toolUse != nil || agent != nil, let status = tag("status", in: part) else { return nil }
            let state: State = switch status {
            case "completed": .finished
            case "failed": .failed
            default: .stopped
            }
            return Notice(toolUse: toolUse, agent: agent, state: state, result: tag("result", in: part))
        }
    }

    private static func tag(_ name: String, in text: String) -> String? {
        guard let start = text.range(of: "<\(name)>"), let end = text.range(of: "</\(name)>", range: start.upperBound ..< text.endIndex) else { return nil }
        return text[start.upperBound ..< end.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public extension [ConversationEntry] {
    var subagentRuns: [SubagentRun] {
        compactMap { entry in
            guard case let .subagent(subagent) = entry.item else { return nil }
            return subagent
        }
    }

    /// The reader fills in what only a subagent's own files know: its step, and that it finished before the notice reached the transcript.
    func withProgress(steps: [String: String], finished: Set<String>) -> [ConversationEntry] {
        map { entry in
            guard case var .subagent(subagent) = entry.item, subagent.isRunning else { return entry }
            if subagent.keys.contains(where: finished.contains) {
                subagent.end(.finished, at: nil, result: nil)
            } else {
                subagent.step = subagent.keys.lazy.compactMap { steps[$0] }.first
            }
            var entry = entry
            entry.item = .subagent(subagent)
            return entry
        }
    }
}
