import Foundation
import KelpieCore
@testable import KelpieThemes
import Testing

struct VSCodeThemeTests {
    private static let path = "themes/main.json"

    private static func read(_ files: [String: String], uiTheme: String? = nil) throws -> VSCodeTheme {
        try VSCodeTheme.read(path, uiTheme: uiTheme) { name in
            guard let text = files[name] else { throw CocoaError(.fileNoSuchFile) }
            return Data(text.utf8)
        }
    }

    private static func colours(_ json: String, uiTheme: String? = nil) throws -> ThemeColours {
        try read([path: json], uiTheme: uiTheme).colours
    }

    private static func rgb(_ hex: String) -> RGB {
        guard let colour = RGB(hex: hex) else { fatalError("bad colour \(hex)") }
        return colour
    }

    private static let names = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]
    private static let sixteen = (names.map { "ansi\($0)" } + names.map { "ansiBright\($0)" })
        .enumerated().map { "\"terminal.\($1)\": \"#0000\(String(format: "%02x", $0))\"" }

    @Test func commentsAndTrailingCommasParse() throws {
        let colours = try Self.colours("""
        // Nord and Solarized ship files like this
        { "type": "dark", /* block */ "colors": { "editor.background": "#102030", }, }
        """)
        #expect(colours.background == Self.rgb("#102030"))
    }

    @Test func aByteOrderMarkParses() throws {
        let colours = try Self.colours("\u{FEFF}{\"type\": \"dark\", \"colors\": {\"editor.background\": \"#102030\"}}")
        #expect(colours.background == Self.rgb("#102030"))
    }

    private static let including = """
    {"include": "./base.json", "colors": {"editor.foreground": "#222222"},
     "tokenColors": [{"scope": "string", "settings": {"foreground": "#00ff00"}}]}
    """

    private static let included = """
    {"type": "light", "colors": {"editor.foreground": "#111111", "editor.background": "#fafafa"},
     "tokenColors": [{"scope": "comment", "settings": {"foreground": "#888888"}}]}
    """

    @Test func includeLoadsFirstAndTheIncluderWins() throws {
        let theme = try Self.read([Self.path: Self.including, "themes/base.json": Self.included])
        #expect(!theme.isDark)
        #expect(theme.colours.foreground == Self.rgb("#222222"))
        #expect(theme.colours.background == Self.rgb("#fafafa"))
        #expect(theme.rules.map(\.selectors) == [["comment"], ["string"]])
    }

    @Test(arguments: ["../../outside.json", "/etc/theme.json"])
    func anIncludeOutsideTheExtensionFails(include: String) {
        #expect(throws: ThemeFileError.outsideExtension(include)) {
            try Self.read([Self.path: "{\"include\": \"\(include)\"}"])
        }
    }

    @Test func includesStopAfterFourLevels() {
        var files = [Self.path: ##"{"include": "./1.json"}"##]
        for level in 1 ... 5 { files["themes/\(level).json"] = "{\"include\": \"./\(level + 1).json\"}" }
        files["themes/6.json"] = "{}"
        #expect(throws: ThemeFileError.tooDeep("themes/5.json")) { try Self.read(files) }
    }

    @Test(arguments: [("#abc", "#aabbcc"), ("#A1B2C3", "#a1b2c3"), ("#fff8", "#888888"), ("#ffffff80", "#808080")])
    func everyHexFormParsesAndAlphaCompositesOverTheBackground(given: String, shown: String) throws {
        let colours = try Self.colours("""
        {"type": "dark", "colors": {"editor.background": "#000000", "editor.foreground": "\(given)"}}
        """)
        #expect(colours.foreground == Self.rgb(shown))
    }

    @Test func anUnreadableColourKeepsTheDefault() throws {
        let colours = try Self.colours(##"{"type": "dark", "colors": {"editor.foreground": "red"}}"##)
        #expect(colours.foreground == Self.rgb("#bbbbbb"))
    }

    @Test func aTmThemeReferenceReadsItsRules() throws {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict><key>settings</key><array>
        <dict><key>settings</key><dict><key>background</key><string>#272822</string><key>foreground</key><string>#F8F8F2</string></dict></dict>
        <dict><key>scope</key><string>comment</string><key>settings</key><dict><key>foreground</key><string>#75715E</string></dict></dict>
        </array></dict></plist>
        """
        let theme = try Self.read([Self.path: ##"{"type": "dark", "tokenColors": "./classic.tmTheme"}"##, "themes/classic.tmTheme": plist])
        #expect(theme.rules.last?.selectors == ["comment"])
        #expect(theme.colours.background == Self.rgb("#272822"))
        #expect(theme.colours.foreground == Self.rgb("#f8f8f2"))
    }

    @Test func missingRolesTakeVSCodeDefaultsForADarkTheme() throws {
        let colours = try Self.colours(##"{"type": "dark"}"##)
        #expect([colours.background, colours.foreground, colours.selection, colours.cursor].map(\.hexString) == ["#1e1e1e", "#bbbbbb", "#264f78", "#aeafad"])
        #expect([colours.currentLine, colours.lineNumber, colours.guide, colours.invisible].map(\.hexString) == ["#282828", "#858585", "#5a5a5a", "#3e3e3e"])
        #expect([colours.added, colours.removed, colours.modified].map(\.hexString) == ["#487e02", "#f14c4c", "#1b81a8"])
    }

    @Test func missingRolesTakeVSCodeDefaultsForALightTheme() throws {
        let colours = try Self.colours(##"{"type": "light"}"##)
        #expect([colours.background, colours.foreground, colours.selection, colours.cursor].map(\.hexString) == ["#ffffff", "#333333", "#add6ff", "#000000"])
        #expect([colours.currentLine, colours.lineNumber, colours.guide, colours.invisible].map(\.hexString) == ["#eeeeee", "#237893", "#d3d3d3", "#d6d6d6"])
        #expect([colours.added, colours.removed, colours.modified].map(\.hexString) == ["#48985d", "#e51400", "#2090d3"])
    }

    @Test func theDeletedGutterFollowsTheErrorColourAndTheLineFollowsItsBorder() throws {
        let colours = try Self.colours(##"{"type": "dark", "colors": {"editorError.foreground": "#ff0000", "editor.lineHighlightBorder": "#333333"}}"##)
        #expect(colours.removed == Self.rgb("#ff0000"))
        #expect(colours.currentLine == Self.rgb("#333333"))
    }

    @Test(arguments: zip(
        [("light", "vs-dark"), ("dark", "vs"), ("hcLight", nil), (nil, "vs"), (nil, "hc-black")] as [(String?, String?)],
        [false, true, false, false, true],
    ))
    func typeBeatsUITheme(given: (type: String?, uiTheme: String?), isDark: Bool) throws {
        let json = given.type.map { "{\"type\": \"\($0)\"}" } ?? "{}"
        #expect(try Self.read([Self.path: json], uiTheme: given.uiTheme).isDark == isDark)
    }

    @Test func terminalColoursNeedAllSixteenANSIColours() throws {
        let all = try Self.colours("{\"type\": \"dark\", \"colors\": {\(Self.sixteen.joined(separator: ", "))}}")
        #expect(all.terminal?.palette.map(\.hexString) == (0 ..< 16).map { String(format: "#0000%02x", $0) })
        let fifteen = try Self.colours("{\"type\": \"dark\", \"colors\": {\(Self.sixteen.dropLast().joined(separator: ", "))}}")
        #expect(fifteen.terminal == nil)
    }

    @Test func terminalRolesFallBackToTheEditorAndTheForeground() throws {
        let colours = try Self.colours("""
        {"type": "dark", "colors": {"editor.background": "#101010", "editor.selectionBackground": "#203040", \(Self.sixteen.joined(separator: ", "))}}
        """)
        #expect(colours.terminal?.background == Self.rgb("#101010"))
        #expect(colours.terminal?.foreground == Self.rgb("#cccccc"))
        #expect(colours.terminal?.cursor == Self.rgb("#cccccc"))
        #expect(colours.terminal?.selection == Self.rgb("#203040"))
    }

    @Test func aMissingOrBrokenFileSaysWhich() {
        #expect(throws: ThemeFileError.notATheme(Self.path)) { try Self.read([Self.path: "[1, 2"]) }
        #expect(throws: ThemeFileError.self) { try Self.read([:]) }
    }
}
