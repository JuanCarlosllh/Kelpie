import Foundation
@testable import KelpieEditor
import Testing

/// The editor recolours only what the highlighter reports, so stale colours appear as soon as incremental and fresh results drift apart.
struct HighlighterTests {
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state
        }
    }

    private static let swiftSample = """
    import Foundation

    /// Greets.
    struct Greeter {
        let name = "Kelpie"
        func greet(times: Int) -> String {
            // Repeat the greeting.
            String(repeating: "hola \\(name) ", count: times * 2)
        }
    }

    """

    private func kind(at offset: Int, in highlights: [Highlight]) -> HighlightKind? {
        highlights.last { NSLocationInRange(offset, $0.range) }?.kind
    }

    private func highlights(_ text: String, grammar id: String) throws -> [Highlight] {
        try Highlighter(grammar: #require(Grammar(id: id)), text: text).highlights(in: NSRange(location: 0, length: text.utf16.count))
    }

    @Test func aSwiftLineGetsItsKeywordStringAndComment() throws {
        let text = "let a = \"x\" // c\n"
        let found = try highlights(text, grammar: "swift")

        #expect(kind(at: 0, in: found) == .keyword)
        #expect(kind(at: 9, in: found) == .string)
        #expect(kind(at: 15, in: found) == .comment)
    }

    struct Sample: Sendable, CustomTestStringConvertible {
        let grammar: String
        let text: String
        let expected: [(Int, HighlightKind)]

        init(_ grammar: String, _ text: String, _ expected: [(Int, HighlightKind)]) {
            self.grammar = grammar
            self.text = text
            self.expected = expected
        }

        var testDescription: String {
            grammar
        }
    }

    private static let newLanguages: [Sample] = [
        Sample("rust", "fn f() { let s = \"x\"; } // c\n", [(0, .keyword), (17, .string), (24, .comment)]),
        Sample("java", "class A { String s = \"x\"; } // c\n", [(0, .keyword), (22, .string), (28, .comment)]),
        Sample(
            "sql",
            "SELECT count(x), 1.5 FROM t WHERE a = 'x'; -- c\n",
            [(0, .keyword), (7, .function), (17, .number), (28, .keyword), (39, .string), (45, .comment)],
        ),
        Sample("terraform", "resource \"x\" \"y\" { a = \"s\" } # c\n", [(0, .keyword), (24, .string), (29, .comment)]),
        Sample("toml", "[table]\nkey = \"s\" # c\n", [(8, .property), (14, .string), (18, .comment)]),
        Sample("dockerfile", "# c\nFROM alpine\nENV A=\"x\"\n", [(0, .comment), (4, .keyword), (16, .keyword), (22, .string)]),
        Sample("make", "include a.mk\n# c\n", [(0, .keyword), (13, .comment)]),
        Sample("gomod", "module x\n// c\ngo 1.22\n", [(0, .keyword), (9, .comment), (14, .keyword)]),
        Sample("gosum", "a v1.0.0 h1:abc=\n", [(12, .constant)]),
        Sample("html", "<!-- c -->\n<div class=\"a\">Hi</div>\n", [(0, .comment), (12, .tag), (16, .attribute), (23, .string)]),
        Sample("xml", "<!-- c -->\n<a b=\"x\">t</a>\n", [(0, .comment), (12, .tag), (14, .property), (17, .string)]),
        Sample("css", "/* c */\n.a { color: red; }\n", [(0, .comment), (13, .property)]),
        Sample("scss", "// c\n$x: 1px;\n.a { width: $x; }\n", [(0, .comment), (19, .property)]),
        Sample(
            "proto",
            "syntax = \"proto3\";\n// c\nmessage A { string b = 1; }\n",
            [(0, .keyword), (9, .string), (19, .comment), (24, .keyword), (36, .type)],
        ),
        Sample("graphql", "# c\nquery Q { user(id: 1) { name } }\n", [(0, .comment), (4, .keyword)]),
        Sample("csharp", "using System;\n// c\nclass A { string s = \"x\"; }\n", [(0, .keyword), (14, .comment), (19, .keyword), (41, .string)]),
        Sample("gotmpl", "{{/* c */}}\n{{ define \"app\" }}{{ .Values.name }}{{ end }}\n", [(2, .comment), (15, .keyword), (22, .string)]),
    ]

    /// The SQL query is written for Neovim: older capture names such as `@float`, and a later pattern that overrides an earlier one.
    @Test(arguments: newLanguages)
    func newLanguagesColourTheirKeywordsStringsAndComments(sample: Sample) throws {
        let found = try highlights(sample.text, grammar: sample.grammar)

        for (offset, kind) in sample.expected {
            #expect(self.kind(at: offset, in: found) == kind, "\(sample.grammar) at \(offset)")
        }
    }

    /// Most queries refine a generic variable pattern later, as tree-sitter and Neovim read them. Go and JSON list specific patterns first.
    @Test(arguments: [
        ("javascript", "function foo() {}\n", 9, HighlightKind.function),
        ("typescript", "function foo(): void {}\n", 9, .function),
        ("python", "def foo():\n    pass\n", 4, .function),
        ("go", "package main\nfunc foo() {}\n", 18, .function),
        ("java", "class A { int getName() { return 1; } }\n", 14, .function),
        ("java", "class A { @Override void f() {} }\n", 11, .attribute),
        ("swift", "func greet() {}\n", 5, .function),
        ("yaml", "key: value\n", 0, .property),
    ])
    func aLaterPatternRefinesAnEarlierOne(grammar: String, text: String, offset: Int, expected: HighlightKind) throws {
        #expect(try kind(at: offset, in: highlights(text, grammar: grammar)) == expected)
    }

    @Test func jsonKeysAndNumbersAreColoured() throws {
        let text = "{\"key\": 12}\n"
        let found = try highlights(text, grammar: "json")

        #expect(kind(at: 2, in: found) == .property)
        #expect(kind(at: 8, in: found) == .number)
    }

    /// Rebuilding the line table on every keystroke costs milliseconds in a large file, so edits update it in place.
    @Test func lineStartsFollowRandomEdits() {
        var generator = SeededGenerator(state: 7)
        let text = NSMutableString(string: Self.swiftSample)
        var lines = LineStarts(text as String)

        for _ in 0 ..< 200 {
            let location = Int.random(in: 0 ... text.length, using: &generator)
            let length = min(Int.random(in: 0 ... 12, using: &generator), text.length - location)
            let insert = ["\n", "a\nb", "", "xyz", "\n\n"].randomElement(using: &generator) ?? ""
            text.replaceCharacters(in: NSRange(location: location, length: length), with: insert)
            lines.replace(NSRange(location: location, length: length), with: insert)

            #expect(lines == LineStarts(text as String))
        }
    }

    /// Keystrokes typed while a parse runs reach the tree as one batch, which must colour exactly as one parse per keystroke.
    @Test(arguments: [1, 5])
    func incrementalHighlightsMatchAFreshParseAfterRandomEdits(batch: Int) throws {
        let grammar = try #require(Grammar(id: "swift"))
        let snippets = ["let ", "\"", "// note\n", "func g() {}\n", "}", "{", " 42", "\n", "é", "/*", "*/"]
        var generator = SeededGenerator(state: 2026)
        let text = NSMutableString(string: Self.swiftSample)
        let highlighter = Highlighter(grammar: grammar, text: text as String)

        for round in 1 ... 50 {
            let location = Int.random(in: 0 ... text.length, using: &generator)
            let length = min(Int.random(in: 0 ... 4, using: &generator), text.length - location)
            let insert = snippets.randomElement(using: &generator) ?? ""
            text.replaceCharacters(in: NSRange(location: location, length: length), with: insert)
            highlighter.edit(replacing: NSRange(location: location, length: length), with: insert)
            guard round.isMultiple(of: batch) else { continue }
            highlighter.parse(text as String)

            let whole = NSRange(location: 0, length: text.length)
            let incremental = highlighter.highlights(in: whole)
            #expect(incremental == Highlighter(grammar: grammar, text: text as String).highlights(in: whole))
            #expect(incremental.allSatisfy { $0.range.length > 0 })
        }
    }
}
