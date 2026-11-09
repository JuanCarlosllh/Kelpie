import Foundation

public enum ThemeSlot: String, Sendable {
    case terminal, editor
}

/// An imported VS Code theme as the theme rows offer it.
public struct ThemeEntry: Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let isDark: Bool
    public let hasTerminal: Bool

    public init(id: String, title: String, isDark: Bool, hasTerminal: Bool) {
        self.id = id
        self.title = title
        self.isDark = isDark
        self.hasTerminal = hasTerminal
    }
}

/// The themes of the four theme rows: Kelpie's own and the imported ones.
public struct ThemeCatalog: Equatable, Sendable {
    public static let bundled = ThemeCatalog(imported: [])

    /// Ghostty palettes with no VS Code theme file to colour the editor.
    static let terminalOnly: Set = [
        "terminal-basic", "terminal-basic-dark", "monokai-pro", "monokai-pro-light", "nord-light", "one-half-dark", "one-half-light",
        "tokyo-night-day", "minimal-kiwi",
    ]

    public let imported: [ThemeEntry]

    /// An import whose id a theme row would refuse is left out, so the rows never offer what they cannot take.
    public init(imported: [ThemeEntry]) {
        self.imported = imported.filter { Self.isThemeID($0.id) && $0.id != EditorThemes.sameAsTerminal }
    }

    /// Sorted by title as Finder sorts, with Same as Terminal first in the editor rows.
    public func choices(for slot: ThemeSlot) -> [SettingChoice] {
        let own = TerminalThemes.choices.filter { slot == .terminal || !Self.terminalOnly.contains($0.value) }
        let added = imported.filter { slot == .editor || $0.hasTerminal }.map { SettingChoice($0.id, $0.title) }
        var seen = Set<String>()
        let themes = (own + added).filter { seen.insert($0.value).inserted }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return slot == .editor ? [SettingChoice(EditorThemes.sameAsTerminal, "Same as Terminal")] + themes : themes
    }

    public func contains(_ id: String, for slot: ThemeSlot) -> Bool {
        choices(for: slot).contains { $0.value == id }
    }

    /// Lowercase ASCII letters, digits and dashes, so a stored id never carries a quote, a slash or a line into a path or a Ghostty file.
    public static func isThemeID(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 100
            && text.unicodeScalars.allSatisfy { ("a" ... "z").contains($0) || ("0" ... "9").contains($0) || $0 == "-" }
    }
}
