/// Only the settings the user changed. Keys and values this build does not know stay stored, so a newer build keeps them.
public struct SettingValues: Equatable, Sendable {
    public private(set) var stored: [SettingKey: SettingValue]

    /// A secret typed into the file by hand is dropped, so it never reaches the state or the next save.
    public init(stored: [SettingKey: SettingValue] = [:]) {
        self.stored = stored.filter { BuiltInSettings.descriptor($0.key)?.kind != .secret }
    }

    public func effective(_ key: SettingKey) -> SettingValue? {
        guard let value = stored[key], BuiltInSettings.descriptor(key)?.kind.accepts(value) == true else { return nil }
        return value
    }

    /// The stored value, or the setting's own default.
    public func resolved(_ setting: SettingDescriptor) -> SettingValue? {
        effective(setting.key) ?? setting.fallback
    }

    public func setting(_ key: SettingKey, to text: String, themes: ThemeCatalog = .bundled) throws(CommandError) -> SettingValues {
        var next = self
        next.stored[key] = try Self.known(key).kind.parse(text, key: key, themes: themes)
        return next
    }

    public func resetting(_ key: SettingKey) throws(CommandError) -> SettingValues {
        _ = try Self.known(key)
        var next = self
        next.stored[key] = nil
        return next
    }

    private static func known(_ key: SettingKey) throws(CommandError) -> SettingDescriptor {
        guard let descriptor = BuiltInSettings.descriptor(key) else { throw .invalidArguments("unknown setting \(key.rawValue)") }
        return descriptor
    }
}
