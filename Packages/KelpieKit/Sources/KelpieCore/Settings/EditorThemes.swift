public enum EditorThemes {
    public static let sameAsTerminal = "terminal"

    /// A terminal theme set in the Ghostty config, or one without a VS Code file, gives the macOS theme of the mode.
    /// An editor id the rows no longer offer, such as a removed import, reads as unset, so it follows the terminal.
    static func resolve(_ editor: SettingValue?, terminal: SettingValue?, macOS: String, catalog: ThemeCatalog) -> String {
        let chosen = editor.map(\.text).flatMap { catalog.contains($0, for: .editor) ? $0 : nil } ?? sameAsTerminal
        guard chosen == sameAsTerminal else { return chosen }
        return terminal.map(\.text).flatMap { $0 != sameAsTerminal && catalog.contains($0, for: .editor) ? $0 : nil } ?? macOS
    }
}
