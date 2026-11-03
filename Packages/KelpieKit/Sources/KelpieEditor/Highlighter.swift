import Foundation
import KelpieCore
import SwiftTreeSitter

public enum HighlightKind: String, CaseIterable, Sendable {
    case keyword, string, comment, type, function, number, constant, property, variable, `operator`, punctuation, tag, attribute, heading, link

    private static let names: [String: HighlightKind] = [
        "keyword": .keyword, "label": .keyword, "variable.builtin": .keyword, "conditional": .keyword, "storageclass": .keyword,
        "repeat": .keyword, "include": .keyword, "exception": .keyword,
        "string": .string, "character": .string, "escape": .string, "text.literal": .string,
        "string.special.key": .property,
        "comment": .comment,
        "type": .type, "constructor": .type,
        "function": .function,
        "number": .number, "float": .number, "boolean": .number,
        "constant": .constant, "symbol": .constant,
        "property": .property, "variable.member": .property, "field": .property,
        "variable": .variable, "parameter": .variable,
        "operator": .operator,
        "punctuation": .punctuation,
        "tag": .tag,
        "attribute": .attribute,
        "text.title": .heading, "markup.heading": .heading,
        "text.uri": .link, "text.reference": .link, "markup.link": .link, "markup.raw": .string, "module": .type,
    ]

    /// The most specific known name wins, so `variable.builtin` is a keyword while `variable.parameter` is a variable.
    init?(capture components: [String]) {
        var name = components[...]
        while !name.isEmpty {
            if let kind = Self.names[name.joined(separator: ".")] {
                self = kind
                return
            }
            name = name.dropLast()
        }
        return nil
    }
}

public struct Highlight: Equatable, Sendable {
    public let range: NSRange
    public let kind: HighlightKind
}

/// Keeps a syntax tree in step with the text, so an edit reparses only what it touched.
///
/// The text is read through `NSString`, because SwiftTreeSitter's `String` readers map every chunk with `Range(_:in:)`,
/// which costs 50 ms per keystroke near the top of a 400 KB file that a text storage bridged in.
public final class Highlighter {
    private static let chunk = 1024

    private let grammar: Grammar
    private let parser = Parser()
    private var tree: MutableTree?
    private var text: NSString
    private var lines: LineStarts

    public init(grammar: Grammar, text: String) {
        self.grammar = grammar
        self.text = text as NSString
        lines = LineStarts(text)
        do {
            try parser.setLanguage(grammar.configuration.language)
            tree = parse(after: nil)
        } catch {
            Log.editor.error("grammar \(grammar.id, privacy: .public) did not load: \(String(describing: error), privacy: .public)")
        }
    }

    /// `range` is in the text before the edit. The tree learns where the text moved, and the next `parse` reads only what changed.
    public func edit(replacing range: NSRange, with inserted: String) {
        let startPoint = lines.point(at: range.location)
        let oldEndPoint = lines.point(at: NSMaxRange(range))
        lines.replace(range, with: inserted)
        let end = range.location + (inserted as NSString).length
        tree?.edit(InputEdit(
            startByte: range.location * 2,
            oldEndByte: NSMaxRange(range) * 2,
            newEndByte: end * 2,
            startPoint: startPoint,
            oldEndPoint: oldEndPoint,
            newEndPoint: lines.point(at: end),
        ))
    }

    /// `text` is the whole text after the edits since the last parse.
    public func parse(_ text: String) {
        self.text = text as NSString
        guard let old = tree, let new = parse(after: old) else { return }
        tree = new
    }

    /// In paint order: outer ranges before the ranges nested in them, and for one range only the pattern its grammar lets win.
    public func highlights(in range: NSRange) -> [Highlight] {
        guard let tree, let query = grammar.configuration.queries[.highlights] else { return [] }
        let cursor = query.execute(in: tree)
        cursor.setRange(range)
        let text = text
        let context = Predicate.Context { range, _ in NSMaxRange(range) <= text.length ? text.substring(with: range) : nil }
        let rank = grammar.firstPatternWins ? 1 : -1
        let captures = cursor.resolve(with: context)
            .flatMap(\.captures)
            .filter { $0.range.length > 0 }
            .sorted { ($0.range.location, -$0.range.length, rank * $0.patternIndex) < ($1.range.location, -$1.range.length, rank * $1.patternIndex) }
        var seen: Set<NSRange> = []
        return captures.compactMap { capture in
            guard seen.insert(capture.range).inserted, let kind = HighlightKind(capture: capture.nameComponents) else { return nil }
            return Highlight(range: capture.range, kind: kind)
        }
    }

    private func parse(after old: MutableTree?) -> MutableTree? {
        let text = text
        return parser.parse(tree: old) { offset, _ in
            let location = offset / 2
            guard location < text.length else { return nil }
            let range = NSRange(location: location, length: min(Self.chunk, text.length - location))
            var units = [unichar](repeating: 0, count: range.length)
            text.getCharacters(&units, range: range)
            return units.withUnsafeBytes { Data($0) }
        }
    }
}

extension LineStarts {
    /// Tree-sitter counts rows by line feed and columns in bytes, two per UTF-16 unit.
    func point(at offset: Int) -> Point {
        let row = line(at: offset)
        return Point(row: row, column: (offset - starts[row]) * 2)
    }
}
