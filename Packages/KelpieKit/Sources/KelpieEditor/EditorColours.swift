import AppKit
import KelpieCore

/// The colours of one theme in one mode.
struct ThemePalette {
    let background: NSColor
    let foreground: NSColor
    let selection: NSColor
    let cursor: NSColor
    let currentLine: NSColor
    let lineNumber: NSColor
    let guide: NSColor
    let invisible: NSColor
    let added: NSColor
    let removed: NSColor
    let modified: NSColor
    let syntax: (HighlightKind) -> NSColor

    /// The system colours of today's editor. Outside its own mode a macOS theme keeps the colours of its mode.
    static func system(fixedTo appearance: NSAppearance.Name?) -> ThemePalette {
        let fix = { (color: NSColor) in appearance.map { fixed(color, in: $0) } ?? color }
        let syntax = Dictionary(uniqueKeysWithValues: HighlightKind.allCases.map { ($0, fix(EditorPalette.color(for: $0))) })
        return ThemePalette(
            background: fix(.textBackgroundColor),
            foreground: fix(.textColor),
            selection: fix(.selectedTextBackgroundColor),
            cursor: fix(.textInsertionPointColor),
            currentLine: fix(NSColor.labelColor.withAlphaComponent(0.05)),
            lineNumber: fix(.secondaryLabelColor),
            guide: fix(.separatorColor),
            invisible: fix(.tertiaryLabelColor),
            added: fix(.systemGreen),
            removed: fix(.systemRed),
            modified: fix(.systemBlue),
            syntax: { syntax[$0] ?? fix(.textColor) },
        )
    }

    init(colours: ThemeColours) {
        background = colours.background.color
        foreground = colours.foreground.color
        selection = colours.selection.color
        cursor = colours.cursor.color
        currentLine = colours.currentLine.color
        lineNumber = colours.lineNumber.color
        guide = colours.guide.color
        invisible = colours.invisible.color
        added = colours.added.color
        removed = colours.removed.color
        modified = colours.modified.color
        let syntax = Dictionary(uniqueKeysWithValues: HighlightKind.allCases.map { ($0, colours.colour(for: $0).color) })
        self.syntax = { syntax[$0] ?? colours.foreground.color }
    }

    private init(
        background: NSColor, foreground: NSColor, selection: NSColor, cursor: NSColor, currentLine: NSColor, lineNumber: NSColor,
        guide: NSColor, invisible: NSColor, added: NSColor, removed: NSColor, modified: NSColor, syntax: @escaping (HighlightKind) -> NSColor,
    ) {
        self.background = background
        self.foreground = foreground
        self.selection = selection
        self.cursor = cursor
        self.currentLine = currentLine
        self.lineNumber = lineNumber
        self.guide = guide
        self.invisible = invisible
        self.added = added
        self.removed = removed
        self.modified = modified
        self.syntax = syntax
    }

    private static func fixed(_ color: NSColor, in appearance: NSAppearance.Name) -> NSColor {
        var resolved = color
        NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
            resolved = color.usingColorSpace(.sRGB) ?? color
        }
        return resolved
    }
}

/// Each colour picks the light or the dark theme when it is drawn, so a switch of the macOS appearance needs no observer.
struct EditorColours {
    private let light: ThemePalette
    private let dark: ThemePalette

    init(light lightID: String, dark darkID: String, themes: any ThemeLoading) {
        light = Self.palette(lightID, themes: themes, macOS: TerminalThemes.macOSLight, other: TerminalThemes.macOSDark, otherAppearance: .darkAqua)
        dark = Self.palette(darkID, themes: themes, macOS: TerminalThemes.macOSDark, other: TerminalThemes.macOSLight, otherAppearance: .aqua)
    }

    var background: NSColor { pick(\.background) }
    var foreground: NSColor { pick(\.foreground) }
    var selection: NSColor { pick(\.selection) }
    var cursor: NSColor { pick(\.cursor) }
    var currentLine: NSColor { pick(\.currentLine) }
    var lineNumber: NSColor { pick(\.lineNumber) }
    var guide: NSColor { pick(\.guide) }
    var invisible: NSColor { pick(\.invisible) }
    var added: NSColor { pick(\.added) }
    var removed: NSColor { pick(\.removed) }
    var modified: NSColor { pick(\.modified) }

    func color(for kind: HighlightKind) -> NSColor {
        Self.dynamic(light.syntax(kind), dark.syntax(kind))
    }

    /// A role at an alpha, for washes over the background.
    func wash(_ role: KeyPath<ThemePalette, NSColor>, alpha: CGFloat) -> NSColor {
        Self.dynamic(light[keyPath: role].withAlphaComponent(alpha), dark[keyPath: role].withAlphaComponent(alpha))
    }

    private func pick(_ role: KeyPath<ThemePalette, NSColor>) -> NSColor {
        Self.dynamic(light[keyPath: role], dark[keyPath: role])
    }

    private static func dynamic(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
    }

    /// The macOS theme of the slot's own mode takes the live system colours. A theme without a file falls back to them.
    private static func palette(
        _ id: String, themes: any ThemeLoading, macOS: String, other: String, otherAppearance: NSAppearance.Name,
    ) -> ThemePalette {
        if id == other { return .system(fixedTo: otherAppearance) }
        guard id != macOS, let colours = themes.colours(of: id) else { return .system(fixedTo: nil) }
        return ThemePalette(colours: colours)
    }
}
