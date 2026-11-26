import Foundation

/// What an agent works on now. Prompt and question text never reach the log.
public struct AgentDetail: Codable, Equatable, Sendable {
    public static let limit = 300

    public let prompt: String?
    public let tool: String?
    public let target: String?
    public let question: String?
    /// The options of the question that the Control Panel can answer, nil when only the terminal can.
    public let choices: AgentChoices?
    /// The tool call of `tool`, and the one whose dialog the open question belongs to.
    public let toolUse: String?
    public let asking: String?
    public let toolAt: Date?
    public let subagents: [Subagent]
    /// The file that the last tool call changed, until the next tool starts.
    public let edited: String?

    public init(
        prompt: String? = nil,
        tool: String? = nil,
        target: String? = nil,
        question: String? = nil,
        choices: AgentChoices? = nil,
        toolUse: String? = nil,
        asking: String? = nil,
        toolAt: Date? = nil,
        subagents: [Subagent] = [],
        edited: String? = nil,
    ) {
        self.prompt = Self.clipped(prompt)
        self.tool = Self.clipped(tool)
        self.target = Self.clipped(target)
        self.question = Self.clipped(question)
        self.choices = choices
        self.toolUse = toolUse
        self.asking = asking
        self.toolAt = toolAt
        self.subagents = subagents
        self.edited = edited
    }

    /// A host of an older build sends no subagents.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            prompt: container.decodeIfPresent(String.self, forKey: .prompt),
            tool: container.decodeIfPresent(String.self, forKey: .tool),
            target: container.decodeIfPresent(String.self, forKey: .target),
            question: container.decodeIfPresent(String.self, forKey: .question),
            choices: container.decodeIfPresent(AgentChoices.self, forKey: .choices),
            toolUse: container.decodeIfPresent(String.self, forKey: .toolUse),
            asking: container.decodeIfPresent(String.self, forKey: .asking),
            toolAt: container.decodeIfPresent(Date.self, forKey: .toolAt),
            subagents: container.decodeIfPresent([Subagent].self, forKey: .subagents) ?? [],
            edited: container.decodeIfPresent(String.self, forKey: .edited),
        )
    }

    public var isEmpty: Bool {
        self == AgentDetail()
    }

    /// The first line that holds text, at most `limit` characters.
    public static func clipped(_ text: String?) -> String? {
        guard let line = text?.split(whereSeparator: \.isNewline).lazy
            .map({ $0.trimmingCharacters(in: .whitespaces) }).first(where: { !$0.isEmpty })
        else { return nil }
        return line.count <= limit ? line : String(line.prefix(limit - 1)) + "…"
    }
}

public extension AgentDetail {
    /// A prompt starts a turn and a tool replaces the last tool. An open question stays until its wait ends,
    /// so a parallel tool or a later notification of the same wait never replaces it.
    func merged(into current: AgentDetail, now: Date) -> AgentDetail {
        if prompt != nil {
            return AgentDetail(prompt: prompt, subagents: current.subagents.filter(\.isRunning))
        } else if tool != nil {
            let asks = question != nil
            return AgentDetail(
                prompt: current.prompt,
                tool: tool,
                target: target,
                question: question ?? current.question,
                choices: asks ? choices : current.choices,
                toolUse: toolUse,
                asking: asks ? toolUse : current.asking,
                toolAt: now,
                subagents: current.subagents,
            )
        } else if question != nil, current.question == nil {
            return AgentDetail(
                prompt: current.prompt,
                tool: current.tool,
                target: current.target,
                question: question,
                choices: choices,
                toolUse: current.toolUse,
                asking: current.toolUse,
                toolAt: current.toolAt,
                subagents: current.subagents,
            )
        }
        return current
    }

    /// A question, its choices and the tool that asked belong to their wait and go when the wait ends.
    func kept(in state: AgentState) -> AgentDetail {
        let subagents = subagents(in: state)
        guard state != .waiting, question != nil || choices != nil || asking != nil else { return with(subagents: subagents) }
        return AgentDetail(prompt: prompt, tool: tool, target: target, toolUse: toolUse, toolAt: toolAt, subagents: subagents, edited: edited)
    }

    func editing(_ path: String?) -> AgentDetail {
        guard let path else { return self }
        return AgentDetail(
            prompt: prompt,
            tool: tool,
            target: target,
            question: question,
            choices: choices,
            toolUse: toolUse,
            asking: asking,
            toolAt: toolAt,
            subagents: subagents,
            edited: path,
        )
    }
}

/// The options of a waiting agent's question, in the order the agent numbers them.
public struct AgentChoices: Codable, Equatable, Sendable {
    public static let limit = 9

    public enum Kind: String, Codable, Sendable {
        case permission, question
    }

    public let kind: Kind
    public let labels: [String]

    /// Nil without options or with more than a digit can pick.
    public init?(kind: Kind, labels: [String]) {
        let clipped = labels.compactMap { AgentDetail.clipped($0) }
        guard !clipped.isEmpty, clipped.count == labels.count, clipped.count <= Self.limit else { return nil }
        self.kind = kind
        self.labels = clipped
    }
}
