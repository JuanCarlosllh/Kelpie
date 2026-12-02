public extension SettingDescriptor {
    private static let newTerminalsOnly = "Applies to new terminals."
    private static let themeKeywords = ["colour", "color", "scheme", "palette", "appearance"]
    private static let themeNote = "Colours set in your Ghostty config override the theme."

    static let appIcon = SettingDescriptor(
        key: "general.app-icon", title: "App icon", keywords: ["dock", "logo"], section: .general, group: "Appearance",
        kind: .choice(AppIconStyle.allCases.map { SettingChoice($0.rawValue, $0.title) }),
        note: "Automatic follows the macOS appearance. A colour shows in the Dock while Kelpie runs.",
        fallback: .string(AppIconStyle.automatic.rawValue),
    )
    static let showClaudeUsage = SettingDescriptor(
        key: "general.claude-usage", title: "Show Claude usage", keywords: ["quota", "limit", "toolbar", "anthropic"], section: .general,
        group: "Toolbar", kind: .toggle, note: "Reads the login of Claude Code to show its 5 hour and weekly limits.", fallback: .bool(true),
    )
    static let notifyWaiting = SettingDescriptor(
        key: "general.notify-waiting", title: "Notify when an agent waits", keywords: ["notification", "alert", "question", "permission", "approval"],
        section: .general, group: "Notifications", kind: .toggle,
        note: "Shows a macOS notification when an agent or an approval starts waiting on you while Kelpie is in the background.",
        fallback: .bool(true),
    )
    static let updateAutomatically = SettingDescriptor(
        key: "general.update-automatically", title: "Update automatically", keywords: ["release", "version", "upgrade", "restart"],
        section: .general, group: "Updates", kind: .toggle,
        note: "Checks GitHub for a new release every few hours, and restarts into it while you are away. Terminals keep running.",
        fallback: .bool(true),
    )
    static let showSidebarSearch = SettingDescriptor(
        key: "general.sidebar-search", title: "Show search field", keywords: ["filter", "find", "projects", "worktrees"], section: .general,
        group: "Sidebar", kind: .toggle, note: "When off, View > Search Sidebar shows the field until Escape hides it again.", fallback: .bool(true),
    )
    static let fontFamily = SettingDescriptor(
        key: "terminal.font-family", title: "Font family", keywords: ["typeface"], section: .terminal, group: "Font", kind: .fontFamily,
    )
    static let fontSize = SettingDescriptor(
        key: "terminal.font-size", title: "Font size", section: .terminal, group: "Font",
        kind: .number(6 ... 72, step: 0.5, unit: "pt"), note: "Tabs zoomed by hand keep their size.",
    )
    static let fontThicken = SettingDescriptor(
        key: "terminal.font-thicken", title: "Thicken font", keywords: ["bold", "weight"], section: .terminal, group: "Font", kind: .toggle,
    )
    static let themeLight = SettingDescriptor(
        key: "terminal.theme-light", title: "Light mode theme", keywords: themeKeywords, section: .terminal, group: "Colors",
        kind: .theme(.terminal), note: themeNote,
    )
    static let themeDark = SettingDescriptor(
        key: "terminal.theme-dark", title: "Dark mode theme", keywords: themeKeywords, section: .terminal, group: "Colors",
        kind: .theme(.terminal), note: themeNote,
    )
    static let cursorStyle = SettingDescriptor(
        key: "terminal.cursor-style", title: "Cursor style", section: .terminal, group: "Cursor",
        kind: .choice([
            SettingChoice("block", "Block"),
            SettingChoice("bar", "Bar"),
            SettingChoice("underline", "Underline"),
            SettingChoice("block_hollow", "Hollow"),
        ]),
    )
    static let cursorBlink = SettingDescriptor(
        key: "terminal.cursor-blink", title: "Blinking cursor", section: .terminal, group: "Cursor", kind: .toggle,
    )
    static let paddingX = SettingDescriptor(
        key: "terminal.padding-x", title: "Horizontal padding", keywords: ["margin"], section: .terminal, group: "Window",
        kind: .number(0 ... 100, step: 1, unit: "pt"), note: newTerminalsOnly,
    )
    static let paddingY = SettingDescriptor(
        key: "terminal.padding-y", title: "Vertical padding", keywords: ["margin"], section: .terminal, group: "Window",
        kind: .number(0 ... 100, step: 1, unit: "pt"), note: newTerminalsOnly,
    )
    static let optionAsAlt = SettingDescriptor(
        key: "terminal.option-as-alt", title: "Option key as Alt", keywords: ["meta"], section: .terminal, group: "Input",
        kind: .choice([
            SettingChoice("false", "Off"),
            SettingChoice("true", "Both"),
            SettingChoice("left", "Left"),
            SettingChoice("right", "Right"),
        ]),
    )
    static let copyOnSelect = SettingDescriptor(
        key: "terminal.copy-on-select", title: "Copy on select", keywords: ["clipboard", "selection"], section: .terminal, group: "Input",
        kind: .toggle,
    )
    static let hideMouseWhileTyping = SettingDescriptor(
        key: "terminal.hide-mouse-while-typing", title: "Hide mouse while typing", keywords: ["pointer"], section: .terminal,
        group: "Input", kind: .toggle,
    )
    static let scrollbackSize = SettingDescriptor(
        key: "terminal.scrollback-size", title: "Scrollback size", keywords: ["history", "buffer"], section: .terminal, group: "Scrollback",
        kind: .number(1 ... 1000, step: 1, unit: "MB"), note: newTerminalsOnly,
    )
    static let showHiddenFiles = SettingDescriptor(
        key: "files.show-hidden", title: "Show hidden files", keywords: ["dotfiles"], section: .files, group: "File List",
        kind: .toggle, fallback: .bool(true),
    )
    static let showIgnoredFiles = SettingDescriptor(
        key: "files.show-ignored", title: "Show ignored files", keywords: ["gitignore"], section: .files, group: "File List",
        kind: .toggle, fallback: .bool(false),
    )
    static let diffLayout = SettingDescriptor(
        key: "diff.layout", title: "Layout", keywords: ["side by side", "split", "unified"], section: .diff, group: "Review",
        kind: .choice([SettingChoice("unified", "Unified"), SettingChoice("split", "Side by Side")]), fallback: .string("unified"),
    )
    static let markdownWidth = SettingDescriptor(
        key: "markdown.width", title: "Text width", keywords: ["column", "reader"], section: .markdown, group: "Reader",
        kind: .choice(MarkdownWidth.allCases.map { SettingChoice($0.rawValue, $0.title) }), fallback: .string(MarkdownWidth.medium.rawValue),
    )
}

public enum BuiltInSettings {
    public static let all: [SettingDescriptor] = [
        .appIcon, .showClaudeUsage, .notifyWaiting, .updateAutomatically, .showSidebarSearch,
        .fontFamily, .fontSize, .fontThicken,
        .themeLight, .themeDark,
        .cursorStyle, .cursorBlink,
        .paddingX, .paddingY,
        .optionAsAlt, .copyOnSelect, .hideMouseWhileTyping,
        .scrollbackSize, .skipConversationPermissions,
        .editorFontFamily, .editorFontSize, .editorLineHeight, .editorLigatures,
        .editorThemeLight, .editorThemeDark,
        .editorWrapLines, .editorLineNumbers, .editorHighlightLine, .editorInvisibles, .editorPageGuide,
        .editorTabWidth, .editorInsertSpaces,
        .editorTrimWhitespace, .editorFinalNewline,
        .showHiddenFiles, .showIgnoredFiles,
        .diffLayout, .diffIgnoreWhitespace, .diffContextLines,
        .markdownWidth,
        .jiraSite, .jiraEmail, .jiraToken,
        .maxWorkers, .workerPlacement, .skipWorkerPermissions, .skipOrchestratorPermissions, .projectsFolder,
    ]

    public static func descriptor(_ key: SettingKey) -> SettingDescriptor? {
        all.first { $0.key == key }
    }
}
