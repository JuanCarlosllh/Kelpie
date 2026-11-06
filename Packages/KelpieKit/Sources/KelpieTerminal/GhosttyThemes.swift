import Foundation
import KelpieCore

enum GhosttyThemes {
    enum Source: Equatable {
        case named(String)
        case bundled(String)
    }

    static let sources: [String: Source] = [
        "catppuccin-latte": .named("Catppuccin Latte"),
        "catppuccin-mocha": .named("Catppuccin Mocha"),
        "dracula": .named("Dracula"),
        "github-dark": .named("GitHub Dark Default"),
        "github-light": .named("GitHub Light Default"),
        "gruvbox-dark": .named("Gruvbox Dark"),
        "gruvbox-light": .named("Gruvbox Light"),
        TerminalThemes.macOSDark: .named("Apple System Colors"),
        TerminalThemes.macOSLight: .named("Apple System Colors Light"),
        "minimal-kiwi": .bundled("minimal-kiwi"),
        "monokai-pro": .named("Monokai Pro"),
        "monokai-pro-light": .named("Monokai Pro Light"),
        "nord": .named("Nord"),
        "nord-light": .named("Nord Light"),
        "one-half-dark": .named("One Half Dark"),
        "one-half-light": .named("One Half Light"),
        "rose-pine": .named("Rose Pine"),
        "rose-pine-dawn": .named("Rose Pine Dawn"),
        "solarized-dark": .named("iTerm2 Solarized Dark"),
        "solarized-light": .named("iTerm2 Solarized Light"),
        "terminal-basic": .named("Terminal Basic"),
        "terminal-basic-dark": .named("Terminal Basic Dark"),
        "tokyo-night": .named("TokyoNight Night"),
        "tokyo-night-day": .named("TokyoNight Day"),
    ]

    /// `imported` holds the written Ghostty file of each imported theme by id.
    static func lines(
        for values: SettingValues,
        themes: URL? = Bundle.module.url(forResource: "themes", withExtension: nil),
        imported: [String: String] = [:],
    ) -> [String] {
        let light = known(values.effective(SettingDescriptor.themeLight.key)?.text, imported: imported)
        let dark = known(values.effective(SettingDescriptor.themeDark.key)?.text, imported: imported)
        guard light != nil || dark != nil else { return [] }
        let lightName = name(of: light, else: TerminalThemes.macOSLight, themes: themes, imported: imported)
        let darkName = name(of: dark, else: TerminalThemes.macOSDark, themes: themes, imported: imported)
        return ["theme = light:\(lightName),dark:\(darkName)"]
    }

    /// Writes a Ghostty file for each imported theme the two rows name, from its hex colours only, and gives each path by id.
    static func writeImported(_ values: SettingValues, themes: (any ThemeLoading)?, into folder: URL) -> [String: String] {
        guard let themes else { return [:] }
        var paths: [String: String] = [:]
        for key in [SettingDescriptor.themeLight.key, SettingDescriptor.themeDark.key] {
            guard let id = values.effective(key)?.text, sources[id] == nil, paths[id] == nil, ThemeCatalog.isThemeID(id),
                  let colours = themes.colours(of: id)?.terminal
            else { continue }
            let url = folder.appending(path: id)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Data(file(for: colours).utf8).write(to: url, options: .atomic)
                paths[id] = url.path
            } catch {
                Log.terminal.error("The Ghostty file of theme \(id, privacy: .public) was not written: \(error.localizedDescription, privacy: .public)")
            }
        }
        return paths
    }

    static func file(for colours: ThemeColours.Terminal) -> String {
        let roles = [
            "background = \(colours.background.hexString)", "foreground = \(colours.foreground.hexString)",
            "cursor-color = \(colours.cursor.hexString)", "selection-background = \(colours.selection.hexString)",
        ]
        return (roles + colours.palette.enumerated().map { "palette = \($0.offset)=\($0.element.hexString)" }).map { $0 + "\n" }.joined()
    }

    /// A stored id without a source, such as a removed import, counts as unset, so the Ghostty config keeps its own theme.
    private static func known(_ id: String?, imported: [String: String]) -> String? {
        id.flatMap { sources[$0] == nil && imported[$0] == nil ? nil : $0 }
    }

    private static func name(of id: String?, else fallback: String, themes: URL?, imported: [String: String] = [:]) -> String {
        switch id.flatMap({ sources[$0] }) {
        case let .named(name):
            return name
        case let .bundled(file):
            if let path = themes?.appendingPathComponent(file).path, !path.contains(where: { ",:=".contains($0) }) { return path }
            Log.terminal.fault("Kelpie's theme folder has a path Ghostty would split, so the macOS theme is used")
            return name(of: fallback, else: fallback, themes: nil)
        case nil:
            if let path = id.flatMap({ imported[$0] }), !path.contains(where: { ",:=".contains($0) }) { return path }
            return name(of: fallback, else: fallback, themes: nil)
        }
    }
}
