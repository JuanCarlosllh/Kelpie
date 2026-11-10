import Foundation

/// What an agent works on now. Prompt and question text never reach the log.
public struct AgentDetail: Codable, Equatable, Sendable {
    public static let limit = 300

    public let prompt: String?
    public let tool: String?
    public let target: String?
    public let question: String?
    public let toolAt: Date?

    public init(prompt: String? = nil, tool: String? = nil, target: String? = nil, question: String? = nil, toolAt: Date? = nil) {
        self.prompt = Self.clipped(prompt)
        self.tool = Self.clipped(tool)
        self.target = Self.clipped(target)
        self.question = Self.clipped(question)
        self.toolAt = toolAt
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
    /// A prompt starts a turn, a tool replaces the last tool, and a question alone keeps the pending tool.
    func merged(into current: AgentDetail, now: Date) -> AgentDetail {
        if prompt != nil {
            AgentDetail(prompt: prompt)
        } else if tool != nil {
            AgentDetail(prompt: current.prompt, tool: tool, target: target, question: question, toolAt: now)
        } else if question != nil {
            AgentDetail(prompt: current.prompt, tool: current.tool, target: current.target, question: question, toolAt: current.toolAt)
        } else {
            current
        }
    }

    /// A question belongs to its wait and goes when the wait ends.
    func kept(in state: AgentState) -> AgentDetail {
        state == .waiting || question == nil ? self : AgentDetail(prompt: prompt, tool: tool, target: target, toolAt: toolAt)
    }
}
