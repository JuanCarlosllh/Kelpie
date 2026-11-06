import Foundation
import KelpieCore
import Observation

@MainActor
@Observable
public final class SettingsModel {
    public private(set) var values: SettingValues
    public var section = SettingSection.terminal
    public var query = ""
    /// The host's list, which it sends after each change, so the Extensions section follows the commands and the updates.
    public var extensions: [ExtensionSnapshot] = []
    /// The panel of File > Install Extension… lives with the main window.
    @ObservationIgnored public var chooseExtension: () -> Void = {}
    private(set) var failures: [SettingKey: String] = [:]
    /// Why the last control of each extension failed, until its next one, and why the last Check for Updates failed.
    private(set) var extensionFailures: [String: String] = [:]
    private(set) var updateCheckFailure: String?
    @ObservationIgnored weak var window: SettingsWindow?
    @ObservationIgnored private let store: any SettingsStoring
    @ObservationIgnored private let terminal: any TerminalConfiguring
    @ObservationIgnored private let files: any FileListConfiguring
    @ObservationIgnored private let reviews: any ReviewConfiguring
    @ObservationIgnored private let editors: any EditorConfiguring
    @ObservationIgnored private let readers: any MarkdownConfiguring

    public init(
        values: SettingValues,
        store: any SettingsStoring,
        terminal: any TerminalConfiguring,
        files: any FileListConfiguring,
        reviews: any ReviewConfiguring,
        editors: any EditorConfiguring,
        readers: any MarkdownConfiguring,
    ) {
        self.values = values
        self.store = store
        self.terminal = terminal
        self.files = files
        self.reviews = reviews
        self.editors = editors
        self.readers = readers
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

    public func open(at key: SettingKey) throws(CommandError) {
        guard let setting = BuiltInSettings.descriptor(key) else { throw .invalidArguments("unknown setting \(key.rawValue)") }
        open(setting.section)
    }

    public func open(_ section: SettingSection) {
        query = ""
        self.section = section
    }

    func edit(_ key: SettingKey, to text: String) {
        window?.run(.setSetting, ["key": key.rawValue, "value": text])
    }

    func revert(_ key: SettingKey) {
        window?.run(.resetSetting, ["key": key.rawValue])
    }

    func show(_ section: SettingSection) {
        window?.run(.openSettings, ["section": section.rawValue])
    }

    func setExtension(_ id: String, enabled: Bool) {
        run(for: id, .enableExtension, ["extension": id, "enabled": String(enabled)])
    }

    func openOptions(of id: String) {
        run(for: id, .openExtensionOptions, ["extension": id])
    }

    func removeExtension(_ id: String) {
        run(for: id, .removeExtension, ["extension": id])
    }

    func approveUpdate(of id: String) {
        run(for: id, .updateExtensions, ["extension": id, "grant": "all"])
    }

    func checkForUpdates() {
        updateCheckFailure = nil
        window?.run(.updateExtensions, [:]) { [weak self] in self?.updateCheckFailure = Self.message(of: $0) }
    }

    private func run(for id: String, _ descriptor: CommandDescriptor, _ arguments: [String: String]) {
        extensionFailures[id] = nil
        window?.run(descriptor, arguments) { [weak self] in self?.extensionFailures[id] = Self.message(of: $0) }
    }

    /// Foundation and WebKit errors come as an NSError with a sentence of their own, and Kelpie's errors describe themselves.
    private static func message(of error: any Error) -> String {
        if let reason = (error as? CommandError).flatMap(\.reason) { return reason }
        return type(of: error) is NSError.Type ? error.localizedDescription : String(describing: error)
    }

    /// Only terminal settings come from Ghostty. The others have their own default, or none, as the system font.
    func inherited(_ key: SettingKey) -> InheritedSetting {
        guard let setting = BuiltInSettings.descriptor(key), setting.section == .terminal, setting.fallback == nil else {
            return InheritedSetting(value: BuiltInSettings.descriptor(key)?.fallback, isFromGhosttyConfig: false)
        }
        return terminal.inherited(key)
    }

    func shown(_ key: SettingKey) -> SettingValue? {
        values.effective(key) ?? inherited(key).value
    }

    private func change(_ key: SettingKey, _ next: (SettingValues) throws -> SettingValues) throws {
        do {
            let changed = try next(values)
            try store.save(changed)
            values = changed
            files.apply(FileVisibility(values: changed))
            reviews.apply(DiffLayout(values: changed))
            reviews.apply(DiffOptions(values: changed))
            editors.apply(EditorSettings(values: changed))
            readers.apply(MarkdownWidth(values: changed))
            if BuiltInSettings.descriptor(key)?.section == .terminal { try terminal.apply(changed) }
            failures[key] = nil
        } catch {
            failures[key] = Self.message(of: error)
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
