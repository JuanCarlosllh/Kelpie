/// How wide the reader's column may grow. Full Width follows the pane.
public enum MarkdownWidth: String, CaseIterable, Sendable {
    case narrow
    case medium
    case wide
    case full

    public init(values: SettingValues = SettingValues()) {
        guard case let .string(text) = values.effective(SettingDescriptor.markdownWidth.key) else {
            self = .medium
            return
        }
        self = Self(rawValue: text) ?? .medium
    }

    public var title: String {
        switch self {
        case .narrow: "Narrow"
        case .medium: "Medium"
        case .wide: "Wide"
        case .full: "Full Width"
        }
    }
}
