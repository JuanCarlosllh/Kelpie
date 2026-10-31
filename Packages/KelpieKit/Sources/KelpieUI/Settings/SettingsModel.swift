import KelpieCore
import Observation

@MainActor
@Observable
public final class SettingsModel {
    public private(set) var values: SettingValues
    public var section = SettingSection.terminal
    public var query = ""
    private(set) var failures: [SettingKey: String] = [:]
    @ObservationIgnored private let store: any SettingsStoring
    @ObservationIgnored private let terminal: any TerminalConfiguring

    public init(values: SettingValues, store: any SettingsStoring, terminal: any TerminalConfiguring) {
        self.values = values
        self.store = store
        self.terminal = terminal
    }

    /// Nil while the search field is empty, so the window shows the selected section.
    var results: [SectionMatches]? {
        SettingsSearch.matches(query, in: BuiltInSettings.all)
    }

    public func set(_ key: SettingKey, to text: String) throws {
        try change(key) { try $0.setting(key, to: text) }
    }

    public func reset(_ key: SettingKey) throws {
        try change(key) { try $0.resetting(key) }
    }

    public func open(at key: SettingKey?) {
        query = ""
        if let key, let setting = BuiltInSettings.descriptor(key) {
            section = setting.section
        }
    }

    func inherited(_ key: SettingKey) -> InheritedSetting {
        terminal.inherited(key)
    }

    func shown(_ key: SettingKey) -> SettingValue? {
        values.effective(key) ?? inherited(key).value
    }

    private func change(_ key: SettingKey, _ next: (SettingValues) throws -> SettingValues) throws {
        do {
            let changed = try next(values)
            try store.save(changed)
            values = changed
            try terminal.apply(changed)
            failures[key] = nil
        } catch {
            failures[key] = (error as? CommandError).flatMap(\.reason) ?? String(describing: error)
            throw error
        }
    }
}

private extension CommandError {
    var reason: String? {
        guard case let .invalidArguments(reason) = self else { return nil }
        return reason
    }
}
