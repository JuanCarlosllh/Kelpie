public enum SettingSection: String, CaseIterable, Codable, Sendable {
    case general
    case terminal
    case editor
    case files
    case diff
    case markdown
    case jira
    case extensions

    public var title: String {
        switch self {
        case .general: "General"
        case .terminal: "Terminal"
        case .editor: "Editor"
        case .files: "Files"
        case .diff: "Diffs"
        case .markdown: "Markdown"
        case .jira: "Jira"
        case .extensions: "Extensions"
        }
    }

    public var symbol: String {
        switch self {
        case .general: "gearshape"
        case .terminal: "terminal"
        case .editor: "curlybraces"
        case .files: "folder"
        case .diff: "plusminus"
        case .markdown: "doc.richtext"
        case .jira: "ticket"
        case .extensions: "puzzlepiece.extension"
        }
    }
}
