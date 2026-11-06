import KelpieCore
import KelpieEditor
@testable import KelpieThemes
import Testing

struct ScopeMapTests {
    private static let black = RGB.hex(0x000000)

    private static func rule(_ scope: Any, _ hex: String) -> TokenRule {
        guard let rule = TokenRule(["scope": scope, "settings": ["foreground": hex]]) else { fatalError("bad rule") }
        return rule
    }

    private static func hex(of scope: String, in rules: [TokenRule]) -> String? {
        ScopeMap.colour(of: scope, in: rules)?.over(black).hexString
    }

    @Test func aDeeperSelectorBeatsAShallowerOneInEitherOrder() {
        let rules = [Self.rule("keyword", "#ff0000"), Self.rule("keyword.operator", "#0000ff")]
        #expect(Self.hex(of: "keyword.operator", in: rules) == "#0000ff")
        #expect(Self.hex(of: "keyword.operator", in: rules.reversed()) == "#0000ff")
        #expect(Self.hex(of: "keyword.control", in: rules) == "#ff0000")
    }

    @Test func theLaterRuleWinsATie() {
        #expect(Self.hex(of: "string", in: [Self.rule("string", "#ff0000"), Self.rule("string", "#00ff00")]) == "#00ff00")
    }

    @Test func selectorsMatchWholeSegmentsOnly() {
        #expect(Self.hex(of: "keyword.operator", in: [Self.rule("keyword.op", "#ff0000")]) == nil)
        #expect(Self.hex(of: "keyword", in: [Self.rule("keyword.operator", "#ff0000")]) == nil)
    }

    @Test func commaListsAndArraysBothMatch() {
        let rules = [Self.rule("string, comment", "#ff0000"), Self.rule(["entity.name.tag", "entity.other.attribute-name"], "#00ff00")]
        #expect(Self.hex(of: "comment.line", in: rules) == "#ff0000")
        #expect(Self.hex(of: "entity.other.attribute-name", in: rules) == "#00ff00")
    }

    @Test(arguments: ["meta.class entity.name.function", "source - comment", "(comment | string)"])
    func contextualSelectorsNeverMatch(selector: String) {
        #expect(Self.hex(of: "entity.name.function", in: [Self.rule(selector, "#ff0000")]) == nil)
        #expect(Self.hex(of: "comment", in: [Self.rule(selector, "#ff0000")]) == nil)
    }

    @Test func aKindTakesItsFirstColouredScopeAndAnUncolouredKindStaysOut() {
        let syntax = ScopeMap.syntax(for: [Self.rule("storage.type", "#ff0000"), Self.rule("variable", "#00ff00")], over: Self.black)
        #expect(syntax["keyword"]?.hexString == "#ff0000")
        #expect(syntax["variable"]?.hexString == "#00ff00")
        #expect(syntax["tag"] == nil)
    }

    @Test func theMapCoversEveryHighlightKind() {
        #expect(Set(ScopeMap.scopes.map(\.key)) == Set(HighlightKind.allCases.map(\.rawValue)))
    }
}

private func hexOf(_ colour: RGB?) -> String? {
    colour.map { "#" + [$0.red, $0.green, $0.blue].map { channel in
        let byte = Int((channel * 255).rounded())
        return (byte < 16 ? "0" : "") + String(byte, radix: 16)
    }.joined() }
}

extension ScopeMapTests {
    private static func syntax(_ objects: [[String: Any]], over background: RGB = black) -> [String: String] {
        ScopeMap.syntax(for: objects.compactMap(TokenRule.init), over: background).mapValues { hexOf($0) ?? "?" }
    }

    private static func object(_ scope: Any, _ hex: String) -> [String: Any] {
        ["scope": scope, "settings": ["foreground": hex]]
    }

    @Test("Catches: the earlier rule wins a tie through a multi-selector rule")
    func laterMultiSelectorRuleWinsATie() {
        let later = Self.syntax([Self.object("string.quoted", "#0000ff"), Self.object("string, string.quoted", "#ff0000")])
        #expect(later["string"] == "#ff0000")
        let earlier = Self.syntax([Self.object("string, string.quoted", "#ff0000"), Self.object("string.quoted", "#0000ff")])
        #expect(earlier["string"] == "#0000ff")
    }

    @Test("Catches: a comma list with line breaks, or an array with a non-string entry, colours only part of its selectors")
    func commaListsWithLineBreaksAndMixedArrays() {
        let comma = Self.syntax([Self.object("keyword.control ,\n  string.quoted,comment", "#ff0000")])
        #expect([comma["keyword"], comma["string"], comma["comment"]] == ["#ff0000", "#ff0000", "#ff0000"])
        let array = Self.syntax([Self.object(["keyword.control", 3, "string.quoted"] as [Any], "#00ff00")])
        #expect([array["keyword"], array["string"]] == ["#00ff00", "#00ff00"])
    }

    @Test("Catches: a descendant, exclusion or grouped selector colours a kind", arguments: [
        "source.js string", "source.js\tstring.quoted", "string -comment", "string.quoted -string.quoted.double", "string & comment",
        "source.js (string, comment)", "string -(comment, keyword)", "meta.x > string", "(string)", "(comment, string)",
    ])
    func contextSelectorsColourNoKind(selector: String) {
        let syntax = Self.syntax([Self.object(selector, "#ff0000")])
        #expect([syntax["string"], syntax["comment"], syntax["keyword"]] == [nil, nil, nil])
    }

    @Test("Catches: a skipped selector in a comma list also drops the plain selectors beside it")
    func plainSelectorSurvivesASkippedNeighbour() {
        let syntax = Self.syntax([Self.object("source.js string, comment.line, string.quoted - comment", "#ff0000")])
        #expect(syntax["comment"] == "#ff0000")
        #expect(syntax["string"] == nil)
    }

    @Test("Catches: a scopeless rule or a rule without a foreground colours the syntax kinds")
    func scopelessAndForegroundlessRulesColourNoKind() {
        let objects: [[String: Any]] = [
            ["settings": ["foreground": "#ff0000", "background": "#000000"]],
            ["scope": "", "settings": ["foreground": "#ff0000"]],
            ["scope": "keyword", "settings": ["fontStyle": "bold"]],
            ["scope": "string", "settings": ["background": "#00ff00"]],
        ]
        #expect(Self.syntax(objects).isEmpty)
    }

    @Test("Catches: a deeper rule without a foreground erases the colour of its parent rule")
    func foregroundlessDeeperRuleKeepsTheParentColour() {
        let syntax = Self.syntax([
            Self.object("keyword", "#ff0000"),
            ["scope": "keyword.control", "settings": ["fontStyle": "italic"]],
            ["scope": "string.quoted", "settings": ["background": "#00ff00"]],
            Self.object("string", "#0000ff"),
        ])
        #expect(syntax["keyword"] == "#ff0000")
        #expect(syntax["string"] == "#0000ff")
    }

    @Test("Catches: a syntax colour with alpha is not composited over the editor background")
    func syntaxColourCompositesOverTheBackground() {
        #expect(Self.syntax([Self.object("comment", "#ffffff80")])["comment"] == "#808080")
    }

    @Test("Catches: the listed order is ignored, so a later candidate scope beats the first")
    func firstListedScopeWinsOverALaterColouredOne() {
        let syntax = Self.syntax([Self.object("storage", "#00ff00"), Self.object("keyword", "#ff0000")])
        #expect(syntax["keyword"] == "#ff0000")
    }

    @Test("Catches: a table entry names a scope of another kind or misspells it, so the kind never takes its colour")
    func everyKindTakesItsOwnScope() {
        let firstScope = [
            "keyword": "keyword.control", "string": "string.quoted", "comment": "comment.line", "type": "entity.name.type",
            "function": "entity.name.function", "number": "constant.numeric", "constant": "constant.language",
            "property": "variable.other.property", "variable": "variable.other", "operator": "keyword.operator",
            "punctuation": "punctuation.separator", "tag": "entity.name.tag", "attribute": "entity.other.attribute-name",
            "heading": "markup.heading", "link": "markup.underline.link",
        ]
        let kinds = HighlightKind.allCases.map(\.rawValue)
        #expect(Set(kinds) == Set(firstScope.keys))
        let colours = kinds.indices.map { "#" + String(0x10 * ($0 + 1), radix: 16) + "0000" }
        let syntax = Self.syntax(kinds.indices.map { Self.object(firstScope[kinds[$0]] ?? "none", colours[$0]) })
        #expect(Set(syntax.keys) == Set(kinds))
        for (index, kind) in kinds.enumerated() {
            #expect(syntax[kind] == colours[index], "\(kind)")
        }
    }
}

extension ScopeMapTests {
    @Test("Catches: a selector with no segments matches every scope")
    func selectorsWithoutSegmentsColourNothing() {
        #expect(Self.syntax([Self.object(".", "#ff0000"), Self.object("..", "#ff0000")]).isEmpty)
    }

    @Test("Catches: syntax alpha composited over black instead of the theme background")
    func syntaxAlphaCompositesOverTheGivenBackground() {
        #expect(Self.syntax([Self.object("string", "#ffffff80")], over: .hex(0xFF0000))["string"] == "#ff8080")
    }
}

extension ScopeMapTests {
    @Test("Catches: constants take the colour of a broad variable rule when the theme colours constant.language itself")
    func constantKindKeepsItsOwnRuleOverABroadVariableRule() {
        for broad in ["variable", "variable.other"] {
            let syntax = Self.syntax([Self.object(broad, "#111111"), Self.object("constant.language", "#ff0000")])
            #expect(syntax["constant"] == "#ff0000", "\(broad) rule")
        }
    }
}

extension ScopeMapTests {
    @Test("Catches: a theme's exact user-constant colour loses to constant.language, or a broad variable rule takes over constants")
    func anExactUserConstantRuleWinsAndABroadOneNever() {
        let exact = Self.syntax([Self.object("constant.language", "#ff0000"), Self.object("variable.other.constant", "#00ff00")])
        #expect(exact["constant"] == "#00ff00")
        let broad = Self.syntax([Self.object("variable.other", "#111111"), Self.object("constant.language", "#ff0000")])
        #expect(broad["constant"] == "#ff0000")
    }
}
