import Foundation
import KelpieCore

/// A VS Code colour theme as `contributes.themes` lists it, with its includes resolved.
public struct VSCodeTheme: Equatable, Sendable {
    /// Reads a file by its path inside the extension.
    public typealias Files = (String) throws -> Data

    static let maxIncludeDepth = 4
    private static let ansiNames = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]
    static let ansi = ansiNames.map { "terminal.ansi\($0)" } + ansiNames.map { "terminal.ansiBright\($0)" }

    public let isDark: Bool
    let colors: [String: RGBA]
    let rules: [TokenRule]

    private struct Layer {
        var type: String?
        var colors: [String: RGBA] = [:]
        var rules: [TokenRule] = []
    }

    public static func read(_ path: String, uiTheme: String?, files: Files) throws(ThemeFileError) -> VSCodeTheme {
        let layer = try layer(ExtensionPath.resolve(path, from: ""), depth: 0, files: files)
        let background = layer.colors["editor.background"] ?? global(\.background, in: layer.rules)
        return VSCodeTheme(isDark: isDark(type: layer.type, uiTheme: uiTheme, background: background), colors: layer.colors, rules: layer.rules)
    }

    public var colours: ThemeColours {
        let defaults = isDark ? VSCodeDefaults.dark : .light
        let background = (colors["editor.background"] ?? Self.global(\.background, in: rules) ?? defaults.background).opaque
        func role(_ keys: String..., or fallback: RGBA) -> RGB {
            (keys.lazy.compactMap { colors[$0] }.first ?? fallback).over(background)
        }
        return ThemeColours(
            isDark: isDark,
            background: background,
            foreground: role("editor.foreground", or: Self.global(\.foreground, in: rules) ?? defaults.foreground),
            selection: role("editor.selectionBackground", or: defaults.selection),
            cursor: role("editorCursor.foreground", or: defaults.cursor),
            currentLine: role("editor.lineHighlightBackground", "editor.lineHighlightBorder", or: defaults.lineHighlightBorder),
            lineNumber: role("editorLineNumber.foreground", or: defaults.lineNumber),
            guide: role("editorRuler.foreground", or: defaults.ruler),
            invisible: role("editorWhitespace.foreground", or: defaults.whitespace),
            added: role("editorGutter.addedBackground", or: defaults.added),
            removed: role("editorGutter.deletedBackground", "editorError.foreground", or: defaults.error),
            modified: role("editorGutter.modifiedBackground", or: defaults.modified),
            syntax: ScopeMap.syntax(for: rules, over: background),
            terminal: terminal(over: background, defaults: defaults),
        )
    }

    private func terminal(over editor: RGB, defaults: VSCodeDefaults) -> ThemeColours.Terminal? {
        let palette = Self.ansi.compactMap { colors[$0] }
        guard palette.count == Self.ansi.count else { return nil }
        let background = colors["terminal.background"]?.over(editor) ?? editor
        let foreground = (colors["terminal.foreground"] ?? defaults.terminalForeground).over(background)
        return ThemeColours.Terminal(
            background: background,
            foreground: foreground,
            cursor: colors["terminalCursor.foreground"]?.over(background) ?? foreground,
            selection: (colors["terminal.selectionBackground"] ?? colors["editor.selectionBackground"] ?? defaults.selection).over(background),
            palette: palette.map { $0.over(background) },
        )
    }

    /// Scopeless rules hold the theme's own colours, and each colour comes from the last one that sets it.
    private static func global(_ colour: KeyPath<TokenRule, RGBA?>, in rules: [TokenRule]) -> RGBA? {
        rules.last { $0.isGlobal && $0[keyPath: colour] != nil }?[keyPath: colour]
    }

    private static func layer(_ path: String, depth: Int, files: Files) throws(ThemeFileError) -> Layer {
        guard depth <= maxIncludeDepth else { throw .tooDeep(path) }
        let bytes = try Self.data(path, files: files)
        guard let object = try? JSONSerialization.jsonObject(with: bytes, options: .json5Allowed) as? [String: Any] else {
            throw .notATheme(path)
        }
        var layer = Layer()
        if let include = object["include"] as? String {
            layer = try self.layer(ExtensionPath.resolve(include, from: path), depth: depth + 1, files: files)
        }
        layer.type = object["type"] as? String ?? layer.type
        let colors = (object["colors"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? String).flatMap(RGBA.init(hex:)) }
        layer.colors.merge(colors) { $1 }
        layer.rules += try rules(object["tokenColors"], in: path, files: files)
        return layer
    }

    private static func rules(_ value: Any?, in path: String, files: Files) throws(ThemeFileError) -> [TokenRule] {
        if let list = value as? [Any] { return list.compactMap(TokenRule.init) }
        guard let reference = value as? String else { return [] }
        let plistPath = try ExtensionPath.resolve(reference, from: path)
        let bytes = try Self.data(plistPath, files: files)
        guard let plist = try? PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any] else {
            throw .notATheme(plistPath)
        }
        return (plist["settings"] as? [Any] ?? []).compactMap(TokenRule.init)
    }

    private static func data(_ path: String, files: Files) throws(ThemeFileError) -> Data {
        do {
            return try files(path)
        } catch {
            throw .unreadable(path)
        }
    }

    private static func isDark(type: String?, uiTheme: String?, background: RGBA?) -> Bool {
        switch type?.lowercased() {
        case "light", "hclight": return false
        case "dark", "hc", "hcdark": return true
        default: break
        }
        switch uiTheme {
        case "vs", "hc-light": return false
        case "vs-dark", "hc-black": return true
        default: return (background?.luminance ?? 0) < 0.5
        }
    }
}
