public extension SettingDescriptor {
    private static let editorThemeKeywords = ["colour", "color", "scheme", "palette", "appearance"]
    private static let editorThemeNote = "Same as Terminal uses macOS colours when the terminal theme comes from your Ghostty config."

    static let editorFontFamily = SettingDescriptor(
        key: "editor.font-family", title: "Font family", keywords: ["typeface"], section: .editor, group: "Font", kind: .fontFamily,
        defaultTitle: "SF Mono",
    )
    static let editorFontSize = SettingDescriptor(
        key: "editor.font-size", title: "Font size", section: .editor, group: "Font",
        kind: .number(8 ... 48, step: 0.5, unit: "pt"), fallback: .number(13),
    )
    static let editorLineHeight = SettingDescriptor(
        key: "editor.line-height", title: "Line height", keywords: ["spacing", "leading"], section: .editor, group: "Font",
        kind: .number(50 ... 200, step: 5, unit: "%"), note: "Below 100 %, lines give up the room the font keeps above its letters.",
        fallback: .number(100),
    )
    static let editorLigatures = SettingDescriptor(
        key: "editor.ligatures", title: "Font ligatures", section: .editor, group: "Font", kind: .toggle, fallback: .bool(true),
    )
    static let editorThemeLight = SettingDescriptor(
        key: "editor.theme-light", title: "Light mode theme", keywords: editorThemeKeywords, section: .editor, group: "Colors",
        kind: .choice(EditorThemes.choices), note: editorThemeNote, fallback: .string(EditorThemes.sameAsTerminal),
    )
    static let editorThemeDark = SettingDescriptor(
        key: "editor.theme-dark", title: "Dark mode theme", keywords: editorThemeKeywords, section: .editor, group: "Colors",
        kind: .choice(EditorThemes.choices), note: editorThemeNote, fallback: .string(EditorThemes.sameAsTerminal),
    )
    static let editorWrapLines = SettingDescriptor(
        key: "editor.wrap-lines", title: "Wrap lines", keywords: ["soft", "word"], section: .editor, group: "Display",
        kind: .toggle, note: "Lines longer than 10,000 characters always wrap in file tabs.", fallback: .bool(true),
    )
    static let editorLineNumbers = SettingDescriptor(
        key: "editor.line-numbers", title: "Line numbers", keywords: ["gutter"], section: .editor, group: "Display",
        kind: .toggle, fallback: .bool(true),
    )
    static let editorHighlightLine = SettingDescriptor(
        key: "editor.highlight-line", title: "Highlight current line", keywords: ["cursor"], section: .editor, group: "Display",
        kind: .toggle, note: "In file tabs.", fallback: .bool(true),
    )
    static let editorInvisibles = SettingDescriptor(
        key: "editor.invisibles", title: "Show invisibles", keywords: ["whitespace", "spaces", "tabs"], section: .editor, group: "Display",
        kind: .choice([SettingChoice("none", "None"), SettingChoice("trailing", "Trailing"), SettingChoice("all", "All")]),
        fallback: .string("none"),
    )
    static let editorPageGuide = SettingDescriptor(
        key: "editor.page-guide", title: "Page guide", keywords: ["ruler", "column", "margin"], section: .editor, group: "Display",
        kind: .choice([
            SettingChoice("off", "Off"),
            SettingChoice("72", "72"),
            SettingChoice("80", "80"),
            SettingChoice("100", "100"),
            SettingChoice("120", "120"),
        ]),
        fallback: .string("off"),
    )
    static let editorTabWidth = SettingDescriptor(
        key: "editor.tab-width", title: "Tab width", keywords: ["indent", "indentation"], section: .editor, group: "Indentation",
        kind: .number(1 ... 16, step: 1, unit: "columns"), fallback: .number(4),
    )
    static let editorInsertSpaces = SettingDescriptor(
        key: "editor.insert-spaces", title: "Tab key inserts spaces", keywords: ["indent", "soft"], section: .editor,
        group: "Indentation", kind: .toggle, fallback: .bool(false),
    )
    static let editorTrimWhitespace = SettingDescriptor(
        key: "editor.trim-whitespace", title: "Trim trailing whitespace", section: .editor, group: "Saving",
        kind: .toggle, note: "Trims every line of the file when it saves.", fallback: .bool(false),
    )
    static let editorFinalNewline = SettingDescriptor(
        key: "editor.final-newline", title: "Insert final newline", keywords: ["end", "eof"], section: .editor, group: "Saving",
        kind: .toggle, fallback: .bool(false),
    )
    static let diffIgnoreWhitespace = SettingDescriptor(
        key: "diff.ignore-whitespace", title: "Ignore whitespace", keywords: ["indentation"], section: .diff, group: "Review",
        kind: .toggle, fallback: .bool(false),
    )
    static let diffContextLines = SettingDescriptor(
        key: "diff.context-lines", title: "Context lines", keywords: ["unchanged", "surrounding"], section: .diff, group: "Review",
        kind: .number(1 ... 1000, step: 1, unit: "lines"), fallback: .number(3),
    )
}
