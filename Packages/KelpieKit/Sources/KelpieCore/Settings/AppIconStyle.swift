/// The colour of the Dock icon while Kelpie runs. Automatic keeps the bundle icon, light or teal by the macOS appearance.
public enum AppIconStyle: String, CaseIterable, Sendable {
    case automatic
    case original
    case light
    case night
    case graphite
    case sky
    case indigo
    case plum
    case crimson
    case sunset
    case ochre
    case mint

    public init(values: SettingValues = SettingValues()) {
        guard case let .string(text) = values.effective(SettingDescriptor.appIcon.key) else {
            self = .automatic
            return
        }
        self = Self(rawValue: text) ?? .automatic
    }

    public var title: String {
        self == .automatic ? "Automatic" : rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }
}
