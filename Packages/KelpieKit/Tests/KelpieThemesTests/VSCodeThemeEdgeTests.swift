import Foundation
import KelpieCore
@testable import KelpieThemes
import Testing

private func hexOf(_ colour: RGB?) -> String? {
    colour.map { String(format: "#%02x%02x%02x", Int(($0.red * 255).rounded()), Int(($0.green * 255).rounded()), Int(($0.blue * 255).rounded())) }
}

private func readAt(_ root: String, uiTheme: String? = "vs-dark", _ files: [String: String]) throws -> VSCodeTheme {
    try VSCodeTheme.read(root, uiTheme: uiTheme) { path in
        guard let text = files[path] else { throw CocoaError(.fileNoSuchFile) }
        return Data(text.utf8)
    }
}

private func ansiColours(skipping skipped: Int? = nil) -> String {
    let names = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]
    let keys = names.map { "terminal.ansi\($0)" } + names.map { "terminal.ansiBright\($0)" }
    return keys.enumerated().filter { $0.offset != skipped }
        .map { "\"\($0.element)\": \"#0000\(String(format: "%02x", $0.offset))\"" }.joined(separator: ",")
}

struct VSCodeThemeEdgeTests {
    private static func colours(_ json: String, uiTheme: String? = nil) throws -> ThemeColours {
        try readAt("themes/main.json", uiTheme: uiTheme, ["themes/main.json": json]).colours
    }

    @Test("Catches: a manifest path that starts with ./ counts the dot as a folder, so an include one level above the extension resolves")
    func dotSlashRootDoesNotHideAnEscape() {
        #expect(throws: ThemeFileError.outsideExtension("../../x.json")) {
            try readAt("./themes/a.json", ["themes/a.json": #"{"include": "../../x.json"}"#, "x.json": "{}"])
        }
        #expect(throws: ThemeFileError.outsideExtension("../x.json")) {
            try readAt("./a.json", ["a.json": #"{"include": "../x.json"}"#, "x.json": "{}"])
        }
    }

    @Test("Catches: an include that leaves the extension loads a file outside it", arguments: [
        ("a.json", "../x.json"), ("themes/a.json", "sub/../../../x.json"), ("a.json", ""),
    ])
    func includeCannotLeaveTheExtension(root: String, include: String) {
        let document = "{\"include\": \"\(include)\"}"
        #expect(throws: ThemeFileError.self) {
            try VSCodeTheme.read(root, uiTheme: "vs-dark") { path in Data((path == root ? document : "{}").utf8) }
        }
    }

    @Test("Catches: an include inside an included file resolves against the root file's folder instead of its own")
    func nestedIncludeEscapeIsRelativeToTheIncludedFile() {
        let files = ["a.json": #"{"include": "themes/b.json"}"#, "themes/b.json": #"{"include": "../../c.json"}"#, "c.json": "{}"]
        #expect(throws: ThemeFileError.outsideExtension("../../c.json")) { try readAt("a.json", files) }
    }

    @Test("Catches: an include loop never ends or loads")
    func includeLoopFails() {
        #expect(throws: ThemeFileError.self) {
            try readAt("a.json", ["a.json": #"{"include": "b.json"}"#, "b.json": #"{"include": "a.json"}"#])
        }
        #expect(throws: ThemeFileError.self) { try readAt("a.json", ["a.json": #"{"include": "a.json"}"#]) }
    }

    @Test("Catches: the include limit is off by one, so a chain of 4 includes fails")
    func fourIncludesStillLoad() throws {
        var files = ["f4.json": ##"{"colors": {"editor.background": "#123456"}}"##]
        for level in 0 ..< 4 { files["f\(level).json"] = "{\"include\": \"f\(level + 1).json\"}" }
        let theme = try readAt("f0.json", files)
        #expect(hexOf(theme.colours.background) == "#123456")
    }

    @Test("Catches: comments, nested trailing commas, CRLF or // and /* inside a string break the parse")
    func messyJsoncParses() throws {
        let text = "\u{FEFF}/* header */\r\n{ // line\r\n \"name\": \"http://x /* y */\",\r\n \"colors\": {\"editor.background\": \"#101010\", /* c */},\r\n"
            + " \"tokenColors\": [ {\"scope\": \"comment\", \"settings\": {\"foreground\": \"#888888\",},}, ],\r\n} // end"
        let colours = try Self.colours(text)
        #expect(hexOf(colours.background) == "#101010")
        #expect(hexOf(colours.syntax["comment"]) == "#888888")
    }

    @Test("Catches: a deeper rule of the included file loses to a shallower rule of the including file")
    func includedDeeperRuleBeatsIncludingShallowerRule() throws {
        let files = [
            "a.json": ##"""
            {"include": "b.json", "tokenColors": [{"scope": "keyword", "settings": {"foreground": "#0000ff"}},
             {"scope": "string", "settings": {"foreground": "#0000ee"}}]}
            """##,
            "b.json": ##"""
            {"tokenColors": [{"scope": "keyword.control", "settings": {"foreground": "#ff0000"}},
             {"scope": "string", "settings": {"foreground": "#00ff00"}}]}
            """##,
        ]
        let syntax = try readAt("a.json", files).colours.syntax
        #expect(hexOf(syntax["keyword"]) == "#ff0000")
        #expect(hexOf(syntax["string"]) == "#0000ee")
    }

    @Test("Catches: a lenient hex parse, or a rounding that truncates", arguments: [
        ("#c8cf", "#000000", "#cc88cc"), ("#0008", "#ffffff", "#777777"), ("#c8c8c8c8", "#000000", "#9d9d9d"), ("#00000000", "#123456", "#123456"),
    ])
    func hexFormsRoundWhenCompositing(foreground: String, background: String, expected: String) throws {
        let colours = try Self.colours(#"{"colors": {"editor.background": "\#(background)", "editor.foreground": "\#(foreground)"}}"#)
        #expect(hexOf(colours.foreground) == expected)
    }

    @Test("Catches: a malformed colour is read as another colour instead of the VS Code default", arguments: [
        "#ggg", "#ff", "#fffff", "#fffffff", "ffffff", "#+fffff", "#-12", "#ＦＦＦ", "#ＦＦＦＦＦＦ", "#fff ", " #fff", "#ff ff", "#0x1", "rgb(1,2,3)", "",
    ])
    func malformedColourFallsBackToTheDefault(text: String) throws {
        let colours = try Self.colours(#"{"type": "dark", "colors": {"editor.foreground": "\#(text)"}}"#)
        #expect(hexOf(colours.foreground) == "#bbbbbb")
    }

    @Test("Catches: the type and uiTheme decision picks the wrong mode", arguments: zip(
        [
            (##"{"type": "dark", "colors": {"editor.background": "#ffffff"}}"##, nil), (
                ##"{"type": "light", "colors": {"editor.background": "#000000"}}"##,
                nil,
            ),
            (##"{"type": "hc"}"##, nil), (##"{"type": "sepia"}"##, "vs"), (##"{"type": "sepia", "colors": {"editor.background": "#ffffff"}}"##, "vs-dark"),
            ("{}", "hc-light"), (##"{"colors": {"editor.background": "#ffffff"}}"##, "vs-dark"),
            (##"{"colors": {"editor.background": "#ffffff"}}"##, nil), (##"{"colors": {"editor.background": "#1e1e1e"}}"##, nil),
            (##"{"colors": {"editor.background": "#fffffe"}}"##, nil),
        ] as [(String, String?)],
        [true, false, true, false, true, false, true, false, true, false],
    ))
    func modeDecision(given: (json: String, uiTheme: String?), isDark: Bool) throws {
        let theme = try readAt("t.json", uiTheme: given.uiTheme, ["t.json": given.json])
        #expect(theme.isDark == isDark)
        if !given.json.contains("editor.background") {
            #expect(hexOf(theme.colours.foreground) == (isDark ? "#bbbbbb" : "#333333"))
            #expect(hexOf(theme.colours.background) == (isDark ? "#1e1e1e" : "#ffffff"))
        }
    }

    @Test("Catches: a theme that sets only a scopeless rule background is taken for dark")
    func globalRuleBackgroundDecidesTheMode() throws {
        let text = ##"{"tokenColors": [{"settings": {"background": "#fafafa", "foreground": "#202020"}}]}"##
        let theme = try readAt("t.json", uiTheme: nil, ["t.json": text])
        #expect(!theme.isDark)
        #expect(hexOf(theme.colours.background) == "#fafafa")
        #expect(hexOf(theme.colours.foreground) == "#202020")
    }

    @Test("Catches: the line highlight border wins over the background, or the deleted gutter colour loses to the error colour")
    func roleFallbackPrecedence() throws {
        let both = try Self.colours(##"{"type": "dark", "colors": {"editor.lineHighlightBorder": "#111111", "editor.lineHighlightBackground": "#222222"}}"##)
        #expect(hexOf(both.currentLine) == "#222222")
        let deleted = try Self.colours(##"{"type": "dark", "colors": {"editorError.foreground": "#123456", "editorGutter.deletedBackground": "#654321"}}"##)
        #expect(hexOf(deleted.removed) == "#654321")
    }

    @Test("Catches: a tmTheme with a BOM, a multi-line scope list or a light scopeless entry is read wrongly")
    func tmThemeWithABomAndAMultiLineScope() throws {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>name</key><string>T</string><key>settings</key><array>
        <dict><key>settings</key><dict><key>background</key><string>#FFFFFF</string><key>foreground</key><string>#101010</string></dict></dict>
        <dict><key>scope</key><string>
          string.quoted,
          comment
        </string><key>settings</key><dict><key>foreground</key><string>#AA0000</string></dict></dict>
        </array></dict></plist>
        """
        let files = ["themes/a.json": #"{"tokenColors": "./t/x.tmTheme"}"#, "themes/t/x.tmTheme": "\u{FEFF}" + plist]
        let theme = try readAt("themes/a.json", uiTheme: nil, files)
        #expect(!theme.isDark)
        #expect(hexOf(theme.colours.background) == "#ffffff")
        #expect(hexOf(theme.colours.foreground) == "#101010")
        #expect(hexOf(theme.colours.syntax["string"]) == "#aa0000")
        #expect(hexOf(theme.colours.syntax["comment"]) == "#aa0000")
    }

    @Test("Catches: a tmTheme path escapes the extension, or an included file's tmTheme resolves against the root file")
    func tmThemePathsAreRelativeAndContained() {
        #expect(throws: ThemeFileError.outsideExtension("../../x.tmTheme")) {
            try readAt("themes/a.json", ["themes/a.json": #"{"tokenColors": "../../x.tmTheme"}"#, "x.tmTheme": "{}"])
        }
        #expect(throws: ThemeFileError.outsideExtension("/x.tmTheme")) {
            try readAt("a.json", ["a.json": #"{"tokenColors": "/x.tmTheme"}"#, "/x.tmTheme": "{}"])
        }
        let files = ["a.json": #"{"include": "themes/b.json"}"#, "themes/b.json": #"{"tokenColors": "x.tmTheme"}"#, "themes/x.tmTheme": "not a plist"]
        #expect(throws: ThemeFileError.notATheme("themes/x.tmTheme")) { try readAt("a.json", files) }
    }

    @Test("Catches: a theme with wrongly typed members crashes or throws instead of taking the defaults")
    func wrongTypesTakeDefaults() throws {
        let colours = try Self.colours(#"{"type": 3, "include": 7, "colors": [], "tokenColors": 5, "semanticTokenColors": {"a": 1}}"#, uiTheme: "vs-dark")
        #expect(hexOf(colours.background) == "#1e1e1e")
        let members = try Self.colours("""
        {"type": "dark", "colors": {"editor.background": 5, "editor.foreground": null},
         "tokenColors": [1, "x", null, {"settings": 3}, {"scope": "keyword"}]}
        """)
        #expect(hexOf(members.foreground) == "#bbbbbb")
        #expect(members.syntax.isEmpty)
    }

    @Test("Catches: a file that is not a theme object reads as an empty theme")
    func nonThemeFilesFail() {
        for text in ["[1, 2]", "", "{ \"colors\": "] {
            #expect(throws: ThemeFileError.notATheme("t.json")) { try readAt("t.json", ["t.json": text]) }
        }
        #expect(throws: ThemeFileError.unreadable("t.json")) { try readAt("t.json", [:]) }
    }

    @Test("Catches: a hostile deeply nested theme file overflows the stack instead of failing")
    func deeplyNestedFileFails() {
        let depth = 100_000
        let json = #"{"colors": "# + String(repeating: "[", count: depth) + String(repeating: "]", count: depth) + "}"
        #expect(throws: ThemeFileError.self) { try readAt("t.json", ["t.json": json]) }
        let plist = "<plist version=\"1.0\">" + String(repeating: "<array>", count: depth) + String(repeating: "</array>", count: depth) + "</plist>"
        #expect(throws: ThemeFileError.self) {
            try readAt("t.json", ["t.json": #"{"tokenColors": "x.tmTheme"}"#, "x.tmTheme": plist])
        }
    }

    @Test("Catches: terminal colours appear with any one ansi colour missing", arguments: Array(0 ..< 16))
    func terminalNeedsEveryAnsiColour(missing: Int) throws {
        #expect(try Self.colours("{\"type\": \"dark\", \"colors\": {\(ansiColours(skipping: missing))}}").terminal == nil)
    }

    @Test("Catches: an invalid ansi colour still counts as set")
    func invalidAnsiColourDoesNotCount() throws {
        let valid = ansiColours()
        let broken = valid.replacingOccurrences(of: "\"#000005\"", with: "\"#00005\"")
        #expect(try Self.colours("{\"type\": \"dark\", \"colors\": {\(valid)}}").terminal != nil)
        #expect(try Self.colours("{\"type\": \"dark\", \"colors\": {\(broken)}}").terminal == nil)
    }

    @Test("Catches: the terminal's own background, foreground and selection are ignored, or a light theme gets the dark foreground")
    func terminalOwnRolesWin() throws {
        let ansi = ansiColours()
        let own = try #require(try Self.colours("""
        {"type": "dark", "colors": {"terminal.background": "#202020", "terminal.foreground": "#eeeeee", "terminal.selectionBackground": "#445566",
        "editor.selectionBackground": "#336699", \(ansi)}}
        """).terminal)
        #expect(hexOf(own.background) == "#202020")
        #expect(hexOf(own.foreground) == "#eeeeee")
        #expect(hexOf(own.selection) == "#445566")
        let light = try #require(try Self.colours("{\"type\": \"light\", \"colors\": {\(ansi)}}").terminal)
        #expect(hexOf(light.foreground) == "#333333")
    }

    @Test("Catches: RGB(hex:) accepts forms other than exactly #rrggbb", arguments: [
        "#fff", "ffffff", "#ffffffff", "#fffffff", "#fffff", "#ggg000", "#+fffff", "#-fffff", "#ＦＦＦＦＦＦ", "", "#", " #ffffff", "#ffffff\n",
    ])
    func rgbHexRejectsOtherForms(text: String) {
        #expect(RGB(hex: text) == nil)
    }
}

extension VSCodeThemeEdgeTests {
    @Test("Catches: token colours with alpha drawn over black instead of the editor background")
    func tokenAlphaCompositesOverTheEditorBackground() throws {
        let colours = try Self.colours(##"""
        {"type": "dark", "colors": {"editor.background": "#ff0000"},
         "tokenColors": [{"scope": "string", "settings": {"foreground": "#ffffff80"}}]}
        """##)
        #expect(colours.syntax["string"]?.hexString == "#ff8080")
    }

    @Test("Catches: only the last scopeless rule counts, or a scopeless rule beats the colors block")
    func scopelessRulesMergeAndTheColorsBlockWins() throws {
        let split = try Self.colours(##"""
        {"type": "dark", "tokenColors": [{"settings": {"foreground": "#111111"}}, {"settings": {"background": "#222222"}}]}
        """##)
        #expect(split.foreground.hexString == "#111111")
        #expect(split.background.hexString == "#222222")
        let both = try Self.colours(##"""
        {"type": "dark", "colors": {"editor.foreground": "#333333"}, "tokenColors": [{"settings": {"foreground": "#111111"}}]}
        """##)
        #expect(both.foreground.hexString == "#333333")
    }

    @Test("Catches: an empty scope list read as the global rule")
    func anEmptyScopeListIsNotGlobal() throws {
        let colours = try Self.colours(##"{"type": "dark", "tokenColors": [{"scope": [], "settings": {"background": "#fafafa"}}]}"##)
        #expect(colours.background.hexString == "#1e1e1e")
    }

    @Test("Catches: the terminal cursor key ignored, the default selection missing, or role alpha drawn over black")
    func terminalCursorDefaultSelectionAndRoleAlpha() throws {
        let colours = try Self.colours("""
        {"type": "dark", "colors": {"editor.background": "#ff0000", "editor.selectionBackground": "#0000ff80",
         "terminalCursor.foreground": "#00ff00", \(ansiColours())}}
        """)
        #expect(colours.selection.hexString == "#7f0080")
        #expect(colours.terminal?.cursor.hexString == "#00ff00")
        let plain = try Self.colours("{\"type\": \"dark\", \"colors\": {\(ansiColours())}}")
        #expect(plain.terminal?.selection.hexString == "#264f78")
    }
}
