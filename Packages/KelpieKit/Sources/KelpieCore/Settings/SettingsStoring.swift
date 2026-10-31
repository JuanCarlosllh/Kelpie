public enum SettingsStoreError: Error, Equatable, CustomStringConvertible {
    case readOnly
    case saveFailed

    public var description: String {
        switch self {
        case .readOnly: "the settings file could not be read, so Kelpie will not overwrite it, see scripts/logs.sh"
        case .saveFailed: "the settings could not be saved, see scripts/logs.sh"
        }
    }
}

@MainActor
public protocol SettingsStoring: AnyObject {
    func load() -> SettingValues
    func save(_ values: SettingValues) throws(SettingsStoreError)
}
