public enum SettingSection: String, CaseIterable, Codable, Sendable {
    case terminal
    case files
    case markdown

    public var title: String {
        switch self {
        case .terminal: "Terminal"
        case .files: "Files"
        case .markdown: "Markdown"
        }
    }

    public var symbol: String {
        switch self {
        case .terminal: "terminal"
        case .files: "folder"
        case .markdown: "doc.richtext"
        }
    }
}
