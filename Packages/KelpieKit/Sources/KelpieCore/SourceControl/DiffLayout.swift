/// How a review shows its files: one column, or the old and the new file side by side.
public enum DiffLayout: String, Equatable, Sendable {
    case unified, split

    public init(values: SettingValues = SettingValues()) {
        let setting = SettingDescriptor.diffLayout
        guard case let .string(text) = values.effective(setting.key) ?? setting.fallback, let layout = DiffLayout(rawValue: text) else {
            self = .unified
            return
        }
        self = layout
    }
}

/// Receives the layout every review shows whenever the setting changes.
@MainActor
public protocol ReviewConfiguring: AnyObject {
    func apply(_ layout: DiffLayout)
    func apply(_ options: DiffOptions)
}
