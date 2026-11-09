public struct ClaudeUsageVisibility: Equatable, Sendable {
    public var isShown: Bool

    public init(isShown: Bool) {
        self.isShown = isShown
    }

    public init(values: SettingValues = SettingValues()) {
        let setting = SettingDescriptor.showClaudeUsage
        isShown = (values.effective(setting.key) ?? setting.fallback) == .bool(true)
    }
}

@MainActor
public protocol ClaudeUsageConfiguring: AnyObject {
    func apply(_ visibility: ClaudeUsageVisibility)
}
