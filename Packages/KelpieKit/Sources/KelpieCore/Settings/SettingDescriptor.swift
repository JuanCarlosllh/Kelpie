public struct SettingDescriptor: Equatable, Sendable {
    public let key: SettingKey
    public let title: String
    public let keywords: [String]
    public let section: SettingSection
    public let group: String
    public let kind: SettingKind
    public let note: String?
    /// The value when the user set none, for settings that the terminal engine does not own.
    public let fallback: SettingValue?
    /// What the row shows while the user set no value, for a default that is no value, such as the system font.
    public let defaultTitle: String?

    public init(
        key: SettingKey,
        title: String,
        keywords: [String] = [],
        section: SettingSection,
        group: String,
        kind: SettingKind,
        note: String? = nil,
        fallback: SettingValue? = nil,
        defaultTitle: String? = nil,
    ) {
        self.key = key
        self.title = title
        self.keywords = keywords
        self.section = section
        self.group = group
        self.kind = kind
        self.note = note
        self.fallback = fallback
        self.defaultTitle = defaultTitle
    }
}
