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
        subject.map { "\(title) · \($0)" } ?? title
    }

    /// The tool's name, or for an MCP tool its server's, such as "Atlassian".
    public var title: String {
        let segments = name.components(separatedBy: "__")
        return segments.first == "mcp" && segments.count >= 3 ? Self.server(segments[1]) : name
    }

    /// What the call works on, on one line: the command, the file, the pattern, or for an MCP tool its own name.
    public var subject: String? {
        let segments = name.components(separatedBy: "__")
        if segments.first == "mcp", segments.count >= 3 { return segments.last }
        let subject = input["command"] ?? input["file_path"].map { ($0 as NSString).lastPathComponent } ?? input["skill"] ?? input["pattern"] ?? input["url"]
        guard let subject, !subject.isEmpty else { return nil }
        let line = subject.split(whereSeparator: \.isNewline).first.map(String.init) ?? subject
        return line.count > 60 ? line.prefix(59) + "…" : line
    }

    public var kind: ToolKind {
        if case let segments = name.components(separatedBy: "__"), segments.first == "mcp", segments.count >= 3 { return .mcp(title) }
        return switch name {
        case "Bash", "BashOutput", "KillShell": .shell
        case "Read", "NotebookRead": .read
        case "Edit", "Write", "MultiEdit", "NotebookEdit": .edit
        case "Grep", "Glob", "LS": .search
        case "WebFetch", "WebSearch": .web
        case "Skill": .skill
        default: .other
        }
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

/// What a tool does, which a conversation shows with a symbol of its own.
public enum ToolKind: Equatable, Sendable {
    case shell, read, edit, search, web, skill, other
    /// A tool of an MCP server, by the server's name.
    case mcp(String)
}
