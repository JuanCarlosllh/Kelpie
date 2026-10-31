@MainActor
public protocol TerminalConfiguring: AnyObject {
    func apply(_ values: SettingValues) throws(TerminalError)
    func inherited(_ key: SettingKey) -> InheritedSetting
}
