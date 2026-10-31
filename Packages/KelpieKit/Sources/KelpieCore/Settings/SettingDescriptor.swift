public struct SettingDescriptor: Equatable, Sendable {
    public let key: SettingKey
    public let title: String
    public let keywords: [String]
    public let section: SettingSection
    public let group: String
    public let kind: SettingKind
    public let note: String?

    public init(
        key: SettingKey,
        title: String,
        keywords: [String] = [],
        section: SettingSection,
        group: String,
        kind: SettingKind,
        note: String? = nil,
    ) {
        self.key = key
        self.title = title
        self.keywords = keywords
        self.section = section
        self.group = group
        self.kind = kind
        self.note = note
    }
}
