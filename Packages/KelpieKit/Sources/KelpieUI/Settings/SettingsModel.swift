import Foundation
import KelpieCore
import Observation

@MainActor
@Observable
public final class SettingsModel {
    public private(set) var values: SettingValues
    /// The bundled themes and the imports, which the theme rows offer and accept.
    public var themes = ThemeCatalog.bundled
    public var section = SettingSection.terminal
    public var query = ""
    /// The host's list, which it sends after each change, so the Extensions section follows the commands and the updates.
    public var extensions: [ExtensionSnapshot] = []
    /// The panel of File > Install Extension… lives with the main window.
    @ObservationIgnored public var chooseExtension: () -> Void = {}
    private(set) var failures: [SettingKey: String] = [:]
    private(set) var hasJiraToken = false
    var jiraProblem: String?
    /// Why the last control of each extension failed, until its next one, and why the last Check for Updates failed.
    private(set) var extensionFailures: [String: String] = [:]
    private(set) var updateCheckFailure: String?
    @ObservationIgnored weak var window: SettingsWindow?
    /// Asks before a destructive control, in a sheet on the settings window.
    @ObservationIgnored var confirm: @MainActor (CloseText) async -> Bool = { _ in false }
    @ObservationIgnored private let store: any SettingsStoring
    @ObservationIgnored let terminal: any TerminalConfiguring
    @ObservationIgnored private let files: any FileListConfiguring
    @ObservationIgnored private let reviews: any ReviewConfiguring
    @ObservationIgnored let editors: any EditorConfiguring
    @ObservationIgnored private let readers: any MarkdownConfiguring
    @ObservationIgnored private let icons: any AppIconConfiguring
    @ObservationIgnored private let secrets: any SecretStoring
    @ObservationIgnored private let jira: any JiraConfiguring
    @ObservationIgnored private let usage: (any ClaudeUsageConfiguring)?
    @ObservationIgnored private let workers: (any WorkerPlacementConfiguring)?
    @ObservationIgnored private let sidebar: (any SidebarSearchConfiguring)?
    @ObservationIgnored let themeStore: (any ThemeStoring)?
    @ObservationIgnored let themeImporter: (any ThemeImporting)?
    var importedExtensions: [ImportedExtension] = []
    var isImportingTheme = false
    var themeProblem: String?
    var lastThemeImport: ThemeImport?
    /// Keychain writes run one after another, so a Remove after a Save never lands first.
    @ObservationIgnored private(set) var tokenWrite: Task<Void, Never>?

    public init(
        values: SettingValues,
        store: any SettingsStoring,
        terminal: any TerminalConfiguring,
        files: any FileListConfiguring,
        reviews: any ReviewConfiguring,
        editors: any EditorConfiguring,
        readers: any MarkdownConfiguring,
        icons: any AppIconConfiguring,
        secrets: any SecretStoring,
        jira: any JiraConfiguring,
        workers: (any WorkerPlacementConfiguring)? = nil,
        themeStore: (any ThemeStoring)? = nil,
        themeImporter: (any ThemeImporting)? = nil,
        usage: (any ClaudeUsageConfiguring)? = nil,
        sidebar: (any SidebarSearchConfiguring)? = nil,
    ) {
        self.values = values
        self.store = store
        self.terminal = terminal
        self.files = files
        self.reviews = reviews
        self.editors = editors
        self.readers = readers
        self.icons = icons
        self.secrets = secrets
        self.jira = jira
        self.themeStore = themeStore
        self.themeImporter = themeImporter
        self.usage = usage
        self.workers = workers
        self.sidebar = sidebar
        importedExtensions = themeStore?.extensions() ?? []
        themes = ThemeCatalog(extensions: importedExtensions)
        hasJiraToken = hasToken(for: values)
    }

    /// Nil while the search field is empty, so the window shows the selected section.
    var results: [SectionMatches]? {
        SettingsSearch.matches(query, in: BuiltInSettings.all)
    }

    public func set(_ key: SettingKey, to text: String) throws {
        try change(key) { try $0.setting(key, to: text, themes: themes) }
    }

    public func reset(_ key: SettingKey) throws {
        guard BuiltInSettings.descriptor(key)?.kind != .secret else {
            if let account = tokenAccount() { writeToken(nil, for: account) }
            return
        }
        try change(key) { try $0.resetting(key) }
    }

    /// The token never becomes a command argument, so it never reaches the socket, the log or the settings file.
    func saveToken(_ text: String) async {
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, let account = tokenAccount() else { return }
        await writeToken(token, for: account).value
    }

    func removeToken() async {
        guard let account = tokenAccount() else { return }
        await writeToken(nil, for: account).value
    }

    public func showJiraProblem(_ text: String?) {
        jiraProblem = text
    }

    var hasJiraAccount: Bool {
        JiraAccount(values: values).keychainAccount != nil
    }

    var jiraSnapshot: JiraSettingsSnapshot {
        JiraSettingsSnapshot(hasToken: hasJiraToken, problem: jiraProblem)
    }

    public func open(at key: SettingKey) throws(CommandError) {
        guard let setting = BuiltInSettings.descriptor(key) else { throw .invalidArguments("unknown setting \(key.rawValue)") }
        open(setting.section)
    }

    public func open(_ section: SettingSection) {
        query = ""
        self.section = section
    }

    @discardableResult
    func edit(_ key: SettingKey, to text: String) -> Task<Void, Never>? {
        window?.run(.setSetting, ["key": key.rawValue, "value": text])
    }

    @discardableResult
    func revert(_ key: SettingKey) -> Task<Void, Never>? {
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
        let name = extensions.first { $0.id == id }?.name ?? "extension"
        Task {
            guard await confirm(.extensionRemoval(name)) else { return }
            run(for: id, .removeExtension, ["extension": id])
        }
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

    /// A stored theme the rows no longer offer reads as unset, as it does for the editor and Ghostty.
    func shown(_ key: SettingKey) -> SettingValue? {
        guard let value = values.effective(key) else { return inherited(key).value }
        if case let .theme(slot) = BuiltInSettings.descriptor(key)?.kind, !themes.contains(value.text, for: slot) { return inherited(key).value }
        return value
    }

    @discardableResult
    private func writeToken(_ token: String?, for account: String) -> Task<Void, Never> {
        let previous = tokenWrite
        let write = Task {
            await previous?.value
            let secrets = secrets
            let outcome = await Task.detached {
                Result { () throws(SecretError) in
                    if let token { try secrets.save(token, for: account) } else { try secrets.delete(account) }
                }
            }.value
            switch outcome {
            case .success:
                jiraProblem = nil
                hasJiraToken = JiraAccount(values: values).keychainAccount == account ? token != nil : hasToken(for: values)
                jira.apply(JiraAccount(values: values))
                jira.tokenChanged()
            case let .failure(error):
                jiraProblem = error.description
            }
        }
        tokenWrite = write
        return write
    }

    /// Read at the click, so a write queued behind a slow one never lands under a site changed meanwhile.
    private func tokenAccount() -> String? {
        guard let account = JiraAccount(values: values).keychainAccount else {
            jiraProblem = "set the site and the email first"
            return nil
        }
        return account
    }

    private func hasToken(for values: SettingValues) -> Bool {
        JiraAccount(values: values).keychainAccount.map(secrets.contains) ?? false
    }

    private func change(_ key: SettingKey, _ next: (SettingValues) throws -> SettingValues) throws {
        do {
            let changed = try next(values)
            try store.save(changed)
            let accountChanged = JiraAccount(values: changed) != JiraAccount(values: values)
            values = changed
            if accountChanged {
                hasJiraToken = hasToken(for: changed)
                jiraProblem = nil
            }
            jira.apply(JiraAccount(values: changed))
            files.apply(FileVisibility(values: changed))
            reviews.apply(DiffLayout(values: changed))
            reviews.apply(DiffOptions(values: changed))
            editors.apply(EditorSettings(values: changed, catalog: themes))
            readers.apply(MarkdownWidth(values: changed))
            icons.apply(AppIconStyle(values: changed))
            usage?.apply(ClaudeUsageVisibility(values: changed))
            workers?.apply(WorkerPlacement(values: changed))
            workers?.apply(WorkerCap(values: changed))
            sidebar?.apply(SidebarSearchVisibility(values: changed))
            if BuiltInSettings.descriptor(key)?.section == .terminal { try terminal.apply(changed) }
            failures[key] = nil
        } catch {
            failures[key] = Self.message(of: error)
            throw error
        }
    }
}

extension CommandError {
    var reason: String? {
        guard case let .invalidArguments(reason) = self else { return nil }
        return reason
    }
}
