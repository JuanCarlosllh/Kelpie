public enum SettingSection: String, CaseIterable, Codable, Sendable {
    case terminal
    case files

    public var title: String {
        switch self {
        case .terminal: "Terminal"
        case .files: "Files"
        }
    }

    public var symbol: String {
        switch self {
        case .terminal: "terminal"
        case .files: "folder"
        }
    }
}
