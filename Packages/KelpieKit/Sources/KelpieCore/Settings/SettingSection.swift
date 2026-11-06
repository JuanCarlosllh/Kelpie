public enum SettingSection: String, CaseIterable, Codable, Sendable {
    case terminal
    case editor
    case files
    case diff
    case markdown
    case extensions

    public var title: String {
        switch self {
        case .terminal: "Terminal"
        case .editor: "Editor"
        case .files: "Files"
        case .diff: "Diffs"
        case .markdown: "Markdown"
        case .extensions: "Extensions"
        }
    }

    public var symbol: String {
        switch self {
        case .terminal: "terminal"
        case .editor: "curlybraces"
        case .files: "folder"
        case .diff: "plusminus"
        case .markdown: "doc.richtext"
        case .extensions: "puzzlepiece.extension"
        }
    }
}
