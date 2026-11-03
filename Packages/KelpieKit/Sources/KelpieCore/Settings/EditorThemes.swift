public enum EditorThemes {
    public static let sameAsTerminal = "terminal"
    private static let terminalOnly: Set = ["terminal-basic", "terminal-basic-dark"]

    public static let ids = TerminalThemes.choices.map(\.value).filter { !terminalOnly.contains($0) }
    public static let choices = [SettingChoice(sameAsTerminal, "Same as Terminal")]
        + TerminalThemes.choices.filter { !terminalOnly.contains($0.value) }

    /// A terminal theme set in the Ghostty config cannot be read, so it gives the macOS theme of the mode.
    static func resolve(_ editor: SettingValue?, terminal: SettingValue?, macOS: String) -> String {
        let chosen = editor?.text ?? sameAsTerminal
        guard chosen == sameAsTerminal else { return chosen }
        return terminal.map(\.text).flatMap { ids.contains($0) ? $0 : nil } ?? macOS
    }
}
