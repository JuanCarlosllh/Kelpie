public enum SettingSection: String, CaseIterable, Codable, Sendable {
    case terminal

    public var title: String {
        switch self {
        case .terminal: "Terminal"
        }
    }

    public var symbol: String {
        switch self {
        case .terminal: "terminal"
        }
    }
}
