public struct FileVisibility: Equatable, Sendable {
    public var showsHidden: Bool
    public var showsIgnored: Bool

    public init(showsHidden: Bool, showsIgnored: Bool) {
        self.showsHidden = showsHidden
        self.showsIgnored = showsIgnored
    }

    public init(values: SettingValues = SettingValues()) {
        self.init(showsHidden: Self.isOn(.showHiddenFiles, in: values), showsIgnored: Self.isOn(.showIgnoredFiles, in: values))
    }

    public func shows(_ entry: FolderEntry) -> Bool {
        (showsHidden || !entry.name.hasPrefix(".")) && (showsIgnored || !entry.isIgnored)
    }

    /// A file inside a hidden folder is hidden too.
    public func shows(_ file: ListedFile) -> Bool {
        (showsHidden || !file.path.split(separator: "/").contains { $0.hasPrefix(".") }) && (showsIgnored || !file.isIgnored)
    }

    private static func isOn(_ setting: SettingDescriptor, in values: SettingValues) -> Bool {
        (values.effective(setting.key) ?? setting.fallback) == .bool(true)
    }
}
