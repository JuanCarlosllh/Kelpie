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

    @Test func jsonKeysAndNumbersAreColoured() throws {
        let text = "{\"key\": 12}\n"
        let found = try highlights(text, grammar: "json")

        #expect(kind(at: 2, in: found) == .property)
        #expect(kind(at: 8, in: found) == .number)
    }

    @Test func anEditThatOpensACommentReportsTheLinesItSwallows() throws {
        let before = "\nlet a = 1\nlet b = 2\n*/\n"
        let after = "/*" + before
        let highlighter = try Highlighter(grammar: #require(Grammar(id: "swift")), text: before)

        let changed = highlighter.edit(replacing: NSRange(location: 0, length: 0), with: 2, in: after)

        let laterLine = (after as NSString).range(of: "let b").location
        #expect(changed.contains { NSLocationInRange(laterLine, $0) })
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

    @Test func incrementalHighlightsMatchAFreshParseAfterRandomEdits() throws {
        let grammar = try #require(Grammar(id: "swift"))
        let snippets = ["let ", "\"", "// note\n", "func g() {}\n", "}", "{", " 42", "\n", "é", "/*", "*/"]
        var generator = SeededGenerator(state: 2026)
        let text = NSMutableString(string: Self.swiftSample)
        let highlighter = Highlighter(grammar: grammar, text: text as String)

        for _ in 0 ..< 50 {
            let location = Int.random(in: 0 ... text.length, using: &generator)
            let length = min(Int.random(in: 0 ... 4, using: &generator), text.length - location)
            let insert = snippets.randomElement(using: &generator) ?? ""
            text.replaceCharacters(in: NSRange(location: location, length: length), with: insert)
            _ = highlighter.edit(replacing: NSRange(location: location, length: length), with: (insert as NSString).length, in: text as String)

            let whole = NSRange(location: 0, length: text.length)
            let incremental = highlighter.highlights(in: whole)
            #expect(incremental == Highlighter(grammar: grammar, text: text as String).highlights(in: whole))
            #expect(incremental.allSatisfy { $0.range.length > 0 })
        }
    }
}
