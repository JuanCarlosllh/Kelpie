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

    static func lines(
        for values: SettingValues,
        themes: URL? = Bundle.module.url(forResource: "themes", withExtension: nil),
    ) -> [String] {
        let light = known(values.effective(SettingDescriptor.themeLight.key)?.text)
        let dark = known(values.effective(SettingDescriptor.themeDark.key)?.text)
        guard light != nil || dark != nil else { return [] }
        let lightName = name(of: light, else: TerminalThemes.macOSLight, themes: themes)
        let darkName = name(of: dark, else: TerminalThemes.macOSDark, themes: themes)
        return ["theme = light:\(lightName),dark:\(darkName)"]
    }

    /// A stored id without a source, such as a removed import, counts as unset, so the Ghostty config keeps its own theme.
    private static func known(_ id: String?) -> String? {
        id.flatMap { sources[$0] == nil ? nil : $0 }
    }

    private static func name(of id: String?, else fallback: String, themes: URL?) -> String {
        switch id.flatMap({ sources[$0] }) {
        case let .named(name):
            return name
        case let .bundled(file):
            if let path = themes?.appendingPathComponent(file).path, !path.contains(where: { ",:=".contains($0) }) { return path }
            Log.terminal.fault("Kelpie's theme folder has a path Ghostty would split, so the macOS theme is used")
            return name(of: fallback, else: fallback, themes: nil)
        case nil:
            return name(of: fallback, else: fallback, themes: nil)
        }
    }
}
