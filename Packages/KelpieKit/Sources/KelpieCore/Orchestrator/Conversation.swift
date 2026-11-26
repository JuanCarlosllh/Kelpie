import Foundation

/// One tool call of the orchestrator that did not go through Kelpie, so it shows in the conversation instead of the activity.
public struct ToolCall: Equatable, Sendable {
    public let name: String
    public let input: [String: String]

    public init(name: String, input: [String: String]) {
        self.name = name
        self.input = input
    }

    /// Such as "Bash · gh pr view 412" or "Atlassian · transitionJiraIssue".
    public var label: String {
        let segments = name.components(separatedBy: "__")
        if segments.first == "mcp", segments.count >= 3, let tool = segments.last {
            return "\(Self.server(segments[1])) · \(tool)"
        }
        let subject = input["command"] ?? input["file_path"].map { ($0 as NSString).lastPathComponent } ?? input["skill"] ?? input["pattern"] ?? input["url"]
        guard let subject, !subject.isEmpty else { return name }
        let line = subject.split(whereSeparator: \.isNewline).first.map(String.init) ?? subject
        return "\(name) · \(line.count > 60 ? line.prefix(59) + "…" : line)"
    }

    /// `claude_ai_Atlassian` reads as Atlassian.
    private static func server(_ raw: String) -> String {
        let trimmed = raw.replacing(/^claude_ai_/, with: "").replacing(/^plugin_[^_]+_/, with: "")
        return trimmed.isEmpty ? raw : trimmed.replacing("_", with: " ")
    }

    var isKelpie: Bool {
        name == "Bash" && (input["command"]?.trimmingCharacters(in: .whitespaces)).map { $0 == "kelpie" || $0.hasPrefix("kelpie ") } == true
    }
}

public enum ConversationItem: Equatable, Sendable {
    case user(String, Date?)
    case reply(String, Date?)
    /// The tools run between two replies, collapsed into one line that expands.
    case tools([ToolCall])
    case subagent(SubagentRun)
    /// A command the user ran with `!` in Claude Code's shell mode, and its output once it ended.
    case shell(String, output: String?, Date?)
    case compacted(Date?)
}

/// An item with an id that survives the read window sliding past earlier lines, and a reply's blocks parsed once off the main actor.
public struct ConversationEntry: Equatable, Sendable, Identifiable {
    public let id: String
    public internal(set) var item: ConversationItem
    public let blocks: [MarkdownBlock]

    public init(id: String, item: ConversationItem, blocks: [MarkdownBlock] = []) {
        self.id = id
        self.item = item
        self.blocks = blocks
    }
}

/// What the user and a Claude Code agent say to each other, read from its transcript, as `docs/adr/0006` and `docs/adr/0008` decide.
public enum Conversation {
    /// The orchestrator hides its `kelpie` calls, whose effects its activity records. Any other tab shows them as it shows every tool.
    public static func entries(from lines: [Data], hidingKelpie: Bool = false) -> [ConversationEntry] {
        var builder = ConversationBuilder(hidesKelpie: hidingKelpie)
        for data in lines {
            guard let line = try? JSONDecoder().decode(TranscriptEntry.self, from: data), line.isSidechain != true else { continue }
            switch line.type {
            case "user": builder.add(user: line)
            case "assistant": builder.add(assistant: line)
            case "attachment": builder.add(queued: line)
            case "system": builder.add(system: line)
            default: continue
            }
        }
        return builder.finished()
    }

    /// A wake-up, a caveat or a reminder is the harness's, not the user's. A typed slash command is the user's.
    /// So is a long paste, which Claude Code wraps in a `pasted_content` tag, and every long message from Kelpie's input arrives as one.
    static func userText(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        guard !raw.hasPrefix("<pasted_content") else { return withoutPasteTags(raw) }
        if let name = tag("command-name", in: raw) {
            let arguments = tag("command-args", in: raw) ?? ""
            return arguments.isEmpty ? name : "\(name) \(arguments)"
        }
        return raw.hasPrefix("<") ? nil : withoutPasteTags(raw)
    }

    private static func withoutPasteTags(_ text: String) -> String? {
        let pasted = text.replacing(/<pasted_content[^>\n]*>\n?/, with: "").replacing(/\n?<\/pasted_content[^>\n]*>/, with: "")
        let trimmed = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Claude Code runs a draft that starts with `!` in its shell instead of sending it to the agent.
    public static func isShell(_ draft: String) -> Bool {
        draft.hasPrefix("!")
    }

    static func shellCommand(_ raw: String?) -> String? {
        raw.flatMap { tag("bash-input", in: $0) }
    }

    /// Nil for a line that is no shell output. Claude Code writes its own note when a command printed nothing.
    static func shellOutput(_ raw: String?) -> String? {
        guard let raw, let stdout = tag("bash-stdout", in: raw) else { return nil }
        let stderr = tag("bash-stderr", in: raw) ?? ""
        return [stdout, stderr].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func tag(_ name: String, in text: String) -> String? {
        guard let start = text.range(of: "<\(name)>"), let end = text.range(of: "</\(name)>", range: start.upperBound ..< text.endIndex) else { return nil }
        return text[start.upperBound ..< end.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Tool calls wait until a reply or a user message ends their run, so they collapse into one item.
private struct ConversationBuilder {
    private static let agentTools: Set<String> = ["Agent", "Task"]

    let hidesKelpie: Bool
    private var items: [ConversationEntry] = []
    private var ids: Set<String> = []
    private var tools: [ToolCall] = []
    private var toolUses: [String?] = []
    private var toolsID: String?
    private var lastShell: Int?
    /// Where each subagent sits in `items`, by the id of its tool call, and by its agent for a forked skill.
    private var subagents: [String: Int] = [:]

    mutating func add(user line: TranscriptEntry) {
        guard let content = line.message?.content else { return }
        endSubagents(in: content, of: line)
        guard line.isMeta != true, line.isCompactSummary != true, !content.isToolResult else { return }
        if let output = Conversation.shellOutput(content.text) {
            endShell(with: output)
            return
        }
        flushTools()
        if let command = Conversation.shellCommand(content.text) {
            lastShell = items.count
            append(.shell(command, output: nil, line.date), id: line.uuid)
        } else if let text = Conversation.userText(content.text) {
            append(.user(text, line.date), id: line.uuid)
        }
    }

    /// Claude Code hands a message typed during a turn to the agent mid-turn, and records it as an attachment, not a user line.
    mutating func add(queued line: TranscriptEntry) {
        guard line.attachment?.type == "queued_command", let prompt = line.attachment?.prompt?.string else { return }
        endSubagents(noticedIn: prompt, at: line.date)
        guard let text = Conversation.userText(prompt) else { return }
        flushTools()
        append(.user(text, line.date), id: line.uuid)
    }

    mutating func add(system line: TranscriptEntry) {
        if line.subtype == "local_command", let launch = ForkedSkillLaunch(in: line.content?.string) {
            let title = AgentDetail.clipped(launch.description) ?? Subagent.skillTask(launch.skillName, arguments: nil)
            appendFork(id: launch.agentId, agent: launch.agentId, title: title, at: line.date)
        }
        guard line.subtype == "compact_boundary" else { return }
        flushTools()
        lastShell = nil
        append(.compacted(line.date), id: line.uuid)
    }

    /// The Skill tool says only in its result that the skill forked, so the call leaves the tools it waited among.
    private mutating func startFork(of call: String, as agent: String, at date: Date?) {
        guard let index = toolUses.firstIndex(of: call) else { return }
        let input = tools.remove(at: index).input
        toolUses.remove(at: index)
        let title = AgentDetail.clipped(Subagent.skillTask(input["skill"], arguments: input["args"])) ?? ""
        appendFork(id: call, agent: agent, title: title, at: date)
    }

    private mutating func appendFork(id: String, agent: String, title: String, at date: Date?) {
        flushTools()
        subagents[id] = items.count
        subagents[agent] = items.count
        let run = SubagentRun(id: id, description: title, kind: Subagent.skillType, started: date, agent: agent)
        append(.subagent(run), id: id)
    }

    mutating func add(assistant line: TranscriptEntry) {
        for (index, block) in (line.message?.content?.blocks ?? []).enumerated() {
            let id = line.uuid.map { "\($0)/\(index)" }
            if block.type == "text", let text = block.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                flushTools()
                append(.reply(text, line.date), id: id, blocks: MarkdownBlocks.parse(text))
            } else if block.type == "tool_use", let name = block.name, Self.agentTools.contains(name), let id = block.id {
                flushTools()
                let input = block.input ?? [:]
                let subagent = SubagentRun(
                    id: id, description: input["description"] ?? "Subagent", kind: input["subagent_type"] ?? "general-purpose", started: line.date,
                )
                subagents[id] = items.count
                append(.subagent(subagent), id: id)
            } else if block.type == "tool_use", let name = block.name {
                let call = ToolCall(name: name, input: block.input ?? [:])
                guard !hidesKelpie || !call.isKelpie else { continue }
                if tools.isEmpty { toolsID = id }
                tools.append(call)
                toolUses.append(block.id)
            }
        }
    }

    /// A foreground subagent ends with its tool result. A background one only launches there and ends with a notice.
    private mutating func endSubagents(in content: TranscriptContent, of line: TranscriptEntry) {
        for block in content.blocks where block.type == "tool_result" {
            guard let id = block.toolUseID, line.toolUseResult?.status != "async_launched" else { continue }
            if line.toolUseResult?.status == "forked" {
                if let agent = line.toolUseResult?.agentId { startFork(of: id, as: agent, at: line.date) }
                continue
            }
            let result = block.content?.text
            let state: SubagentRun.State = block.isError != true ? .finished : result?.contains("interrupted") == true ? .stopped : .failed
            update(id) { $0.end(state, at: line.date, result: result) }
        }
        endSubagents(noticedIn: content.text ?? "", at: line.date)
    }

    private mutating func endSubagents(noticedIn text: String, at date: Date?) {
        for notice in SubagentRun.notices(in: text) {
            guard let known = [notice.toolUse, notice.agent].compactMap(\.self).first(where: { subagents[$0] != nil }) else { continue }
            update(known) { $0.end(notice.state, at: date, result: notice.result) }
        }
    }

    private mutating func update(_ id: String, _ change: (inout SubagentRun) -> Void) {
        guard let index = subagents[id], case var .subagent(subagent) = items[index].item else { return }
        change(&subagent)
        items[index].item = .subagent(subagent)
    }

    private mutating func endShell(with output: String) {
        guard let index = lastShell, case let .shell(command, nil, date) = items[index].item else { return }
        items[index].item = .shell(command, output: output, date)
        lastShell = nil
    }

    mutating func finished() -> [ConversationEntry] {
        flushTools()
        return items
    }

    private mutating func flushTools() {
        if !tools.isEmpty { append(.tools(tools), id: toolsID) }
        tools = []
        toolUses = []
        toolsID = nil
    }

    /// A line without a uuid, or a uuid seen twice, falls back to the position, which is unique but shifts with the window.
    private mutating func append(_ item: ConversationItem, id: String?, blocks: [MarkdownBlock] = []) {
        let unique = id.flatMap { ids.insert($0).inserted ? $0 : nil } ?? "#\(items.count)"
        items.append(ConversationEntry(id: unique, item: item, blocks: blocks))
    }
}

private struct TranscriptEntry: Decodable {
    let type: String?
    let subtype: String?
    let uuid: String?
    let isSidechain: Bool?
    let isMeta: Bool?
    let isCompactSummary: Bool?
    let timestamp: String?
    let message: TranscriptMessage?
    let attachment: TranscriptAttachment?
    let toolUseResult: ToolUseResult?
    let content: LooseString?

    var date: Date? {
        timestamp.flatMap { try? Date($0, strategy: .iso8601) }
    }
}

/// Claude Code's record of a tool's outcome, which is text for some tools and an object for the Agent tool.
private struct ToolUseResult: Decodable {
    let status: String?
    let agentId: String?

    init(from decoder: any Decoder) throws {
        let fields = try? decoder.container(keyedBy: CodingKeys.self)
        status = try? fields?.decodeIfPresent(String.self, forKey: .status)
        agentId = try? fields?.decodeIfPresent(String.self, forKey: .agentId)
    }

    private enum CodingKeys: String, CodingKey {
        case status, agentId
    }
}

/// Claude Code records a slash command whose skill forks as its output and this tag, with no tool call.
private struct ForkedSkillLaunch: Decodable {
    let agentId: String
    let skillName: String?
    let description: String?

    init?(in content: String?) {
        guard let json = content.flatMap({ Conversation.tag("forked-skill-launch", in: $0) }),
              let launch = try? JSONDecoder().decode(Self.self, from: Data(json.utf8)) else { return nil }
        agentId = launch.agentId
        skillName = launch.skillName
        description = launch.description?.replacing("&lt;", with: "<").replacing("&gt;", with: ">").replacing("&amp;", with: "&")
    }
}

private struct TranscriptAttachment: Decodable {
    let type: String?
    let prompt: LooseString?
}

private struct TranscriptMessage: Decodable {
    let content: TranscriptContent?
}

private enum TranscriptContent: Decodable {
    case text(String)
    case blocks([TranscriptBlock])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            self = .text(text)
        } else {
            self = try .blocks(container.decode([TranscriptBlock].self))
        }
    }

    var text: String? {
        switch self {
        case let .text(text): text
        case let .blocks(blocks): blocks.compactMap { $0.type == "text" ? $0.text : nil }.joined(separator: "\n")
        }
    }

    var blocks: [TranscriptBlock] {
        guard case let .blocks(blocks) = self else { return [] }
        return blocks
    }

    var isToolResult: Bool {
        blocks.contains { $0.type == "tool_result" }
    }
}

private struct TranscriptBlock: Decodable {
    let type: String
    let text: String?
    let id: String?
    let name: String?
    let input: [String: String]?
    let toolUseID: String?
    let isError: Bool?
    let content: TranscriptContent?

    private enum CodingKeys: String, CodingKey {
        case type, text, id, name, input, content
        case toolUseID = "tool_use_id"
        case isError = "is_error"
    }

    /// Only the string values of a tool's input are kept, which is all a label needs.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        id = try? container.decodeIfPresent(String.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        toolUseID = try? container.decodeIfPresent(String.self, forKey: .toolUseID)
        isError = try? container.decodeIfPresent(Bool.self, forKey: .isError)
        content = try? container.decodeIfPresent(TranscriptContent.self, forKey: .content)
        let raw = try? container.decodeIfPresent([String: LooseString].self, forKey: .input)
        input = raw?.compactMapValues(\.string)
    }
}

private struct LooseString: Decodable {
    let string: String?

    init(from decoder: any Decoder) throws {
        string = try? decoder.singleValueContainer().decode(String.self)
    }
}
