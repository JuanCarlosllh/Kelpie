public enum SettingSection: String, CaseIterable, Codable, Sendable {
    case terminal
    case editor
    case files
    case diff
    case markdown
    case jira

    public var title: String {
        switch self {
        case .terminal: "Terminal"
        case .editor: "Editor"
        case .files: "Files"
        case .diff: "Diffs"
        case .markdown: "Markdown"
        case .jira: "Jira"
        }
    }

    public var symbol: String {
        switch self {
        case .terminal: "terminal"
        case .editor: "curlybraces"
        case .files: "folder"
        case .diff: "plusminus"
        case .markdown: "doc.richtext"
        case .jira: "ticket"
        }
    }
}
