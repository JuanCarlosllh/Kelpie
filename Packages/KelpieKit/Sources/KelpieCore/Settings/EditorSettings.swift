/// How file tabs and reviews show text, read from the settings with each setting's default.
public struct EditorSettings: Equatable, Sendable {
    public enum Invisibles: String, Sendable {
        case none, trailing, all
    }

    public var fontFamily: String?
    public var fontSize: Double
    /// A multiple of the font's own line height.
    public var lineHeight: Double
    public var usesLigatures: Bool
    public var lightTheme: String
    public var darkTheme: String
    public var wrapsLines: Bool
    public var showsLineNumbers: Bool
    public var highlightsLine: Bool
    public var invisibles: Invisibles
    public var pageGuide: Int?
    public var tabWidth: Int
    public var insertsSpaces: Bool
    public var trimsWhitespace: Bool
    public var addsFinalNewline: Bool

    public init(values: SettingValues = SettingValues(), catalog: ThemeCatalog = .bundled) {
        fontFamily = values.effective(SettingDescriptor.editorFontFamily.key)?.text
        fontSize = Self.number(.editorFontSize, in: values)
        lineHeight = Self.number(.editorLineHeight, in: values) / 100
        usesLigatures = Self.isOn(.editorLigatures, in: values)
        lightTheme = EditorThemes.resolve(
            values.resolved(.editorThemeLight), terminal: values.effective(SettingDescriptor.themeLight.key),
            macOS: TerminalThemes.macOSLight, catalog: catalog,
        )
        darkTheme = EditorThemes.resolve(
            values.resolved(.editorThemeDark), terminal: values.effective(SettingDescriptor.themeDark.key),
            macOS: TerminalThemes.macOSDark, catalog: catalog,
        )
        wrapsLines = Self.isOn(.editorWrapLines, in: values)
        showsLineNumbers = Self.isOn(.editorLineNumbers, in: values)
        highlightsLine = Self.isOn(.editorHighlightLine, in: values)
        invisibles = values.resolved(.editorInvisibles).flatMap { Invisibles(rawValue: $0.text) } ?? .none
        pageGuide = values.resolved(.editorPageGuide).flatMap { Int($0.text) }
        tabWidth = Int(Self.number(.editorTabWidth, in: values))
        insertsSpaces = Self.isOn(.editorInsertSpaces, in: values)
        trimsWhitespace = Self.isOn(.editorTrimWhitespace, in: values)
        addsFinalNewline = Self.isOn(.editorFinalNewline, in: values)
    }

    private static func isOn(_ setting: SettingDescriptor, in values: SettingValues) -> Bool {
        values.resolved(setting) == .bool(true)
    }

    private static func number(_ setting: SettingDescriptor, in values: SettingValues) -> Double {
        guard case let .number(number) = values.resolved(setting) else { return 0 }
        return number
    }
}

/// Receives the editor settings that every file tab and review shows whenever one changes.
@MainActor
public protocol EditorConfiguring: AnyObject {
    func apply(_ settings: EditorSettings)
    /// Draws again with the current themes, as after an import, even when the settings did not change.
    func restyle(_ settings: EditorSettings)
}

public extension EditorConfiguring {
    func restyle(_ settings: EditorSettings) {
        apply(settings)
    }
}
