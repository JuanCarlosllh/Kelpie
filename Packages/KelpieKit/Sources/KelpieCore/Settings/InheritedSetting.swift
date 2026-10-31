/// What a setting with no Kelpie value falls back to. A nil value means the terminal engine cannot report it.
public struct InheritedSetting: Equatable, Sendable {
    public let value: SettingValue?
    public let isFromGhosttyConfig: Bool

    public init(value: SettingValue?, isFromGhosttyConfig: Bool) {
        self.value = value
        self.isFromGhosttyConfig = isFromGhosttyConfig
    }
}
