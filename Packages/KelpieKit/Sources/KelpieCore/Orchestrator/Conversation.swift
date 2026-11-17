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
}

/// What the user and the orchestrator say to each other, read from the orchestrator's transcript, as `docs/adr/0006` decides.
public enum Conversation {
    public static func items(from lines: [Data]) -> [ConversationItem] {
        var builder = ConversationBuilder()
        for data in lines {
            guard let line = try? JSONDecoder().decode(TranscriptEntry.self, from: data), line.isSidechain != true else { continue }
            switch line.type {
            case "user": builder.add(user: line)
            case "assistant": builder.add(assistant: line)
            case "attachment": builder.add(queued: line)
            default: continue
            }
        }
        return builder.finished()
    }

    /// A wake-up, a caveat or a reminder is the harness's, not the user's. A typed slash command is the user's.
    static func userText(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if let name = tag("command-name", in: raw) {
            let arguments = tag("command-args", in: raw) ?? ""
            return arguments.isEmpty ? name : "\(name) \(arguments)"
        }
        return raw.hasPrefix("<") ? nil : raw
    }

    private static func tag(_ name: String, in text: String) -> String? {
        guard let start = text.range(of: "<\(name)>"), let end = text.range(of: "</\(name)>", range: start.upperBound ..< text.endIndex) else { return nil }
        return text[start.upperBound ..< end.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Tool calls wait until a reply or a user message ends their run, so they collapse into one item.
private struct ConversationBuilder {
    private var items: [ConversationItem] = []
    private var tools: [ToolCall] = []

    mutating func add(user line: TranscriptEntry) {
        guard line.isMeta != true, let content = line.message?.content, !content.isToolResult else { return }
        flushTools()
        if let text = Conversation.userText(content.text) { items.append(.user(text, line.date)) }
    }

    /// Claude Code hands a message typed during a turn to the agent mid-turn, and records it as an attachment, not a user line.
    mutating func add(queued line: TranscriptEntry) {
        guard line.attachment?.type == "queued_command", let text = Conversation.userText(line.attachment?.prompt?.string) else { return }
        flushTools()
        items.append(.user(text, line.date))
    }

    mutating func add(assistant line: TranscriptEntry) {
        for block in line.message?.content?.blocks ?? [] {
            if block.type == "text", let text = block.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                flushTools()
                items.append(.reply(text, line.date))
            } else if block.type == "tool_use", let name = block.name {
                let call = ToolCall(name: name, input: block.input ?? [:])
                if !call.isKelpie { tools.append(call) }
            }
        }
    }

    mutating func finished() -> [ConversationItem] {
        flushTools()
        return items
    }

    private mutating func flushTools() {
        if !tools.isEmpty { items.append(.tools(tools)) }
        tools = []
    }
}

private struct TranscriptEntry: Decodable {
    let type: String?
    let isSidechain: Bool?
    let isMeta: Bool?
    let timestamp: String?
    let message: TranscriptMessage?
    let attachment: TranscriptAttachment?

    var date: Date? {
        timestamp.flatMap { try? Date($0, strategy: .iso8601) }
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
    let name: String?
    let input: [String: String]?

    private enum CodingKeys: String, CodingKey {
        case type, text, name, input
    }

    /// Only the string values of a tool's input are kept, which is all a label needs.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        name = try container.decodeIfPresent(String.self, forKey: .name)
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
