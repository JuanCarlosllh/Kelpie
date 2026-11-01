import Foundation
import KelpieCore
import SwiftTreeSitter

public enum HighlightKind: String, Sendable {
    case keyword, string, comment, type, function, number, constant, property, variable, `operator`, punctuation, tag, attribute, heading, link

    private static let names: [String: HighlightKind] = [
        "keyword": .keyword, "label": .keyword, "variable.builtin": .keyword,
        "string": .string, "character": .string, "escape": .string, "text.literal": .string,
        "string.special.key": .property,
        "comment": .comment,
        "type": .type, "constructor": .type,
        "function": .function,
        "number": .number, "boolean": .number,
        "constant": .constant,
        "property": .property, "variable.member": .property,
        "variable": .variable,
        "operator": .operator,
        "punctuation": .punctuation,
        "tag": .tag,
        "attribute": .attribute,
        "text.title": .heading,
        "text.uri": .link, "text.reference": .link,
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
public final class Highlighter {
    private let grammar: Grammar
    private let parser = Parser()
    private var tree: MutableTree?
    private var text: String
    private var lines: LineStarts

    public init(grammar: Grammar, text: String) {
        self.grammar = grammar
        self.text = text
        lines = LineStarts(text)
        do {
            try parser.setLanguage(grammar.configuration.language)
            tree = parser.parse(text)
        } catch {
            Log.editor.error("grammar \(grammar.id, privacy: .public) did not load: \(String(describing: error), privacy: .public)")
        }
    }

    /// `range` is in the text before the edit and `text` is the whole text after it. Returns the ranges whose colours may differ.
    public func edit(replacing range: NSRange, with length: Int, in text: String) -> [NSRange] {
        let startPoint = lines.point(at: range.location)
        let oldEndPoint = lines.point(at: NSMaxRange(range))
        self.text = text
        lines = LineStarts(text)
        guard let old = tree else { return [] }
        old.edit(InputEdit(
            startByte: range.location * 2,
            oldEndByte: NSMaxRange(range) * 2,
            newEndByte: (range.location + length) * 2,
            startPoint: startPoint,
            oldEndPoint: oldEndPoint,
            newEndPoint: lines.point(at: range.location + length),
        ))
        guard let new = parser.parse(tree: old, string: text) else { return [] }
        tree = new
        let changed = new.changedRanges(from: old).map { range in
            NSRange(location: Int(range.bytes.lowerBound) / 2, length: Int(range.bytes.upperBound - range.bytes.lowerBound) / 2)
        }
        return changed + [NSRange(location: range.location, length: length)]
    }

    /// In paint order: outer ranges before the ranges nested in them, and for one range only its first pattern, as tree-sitter ranks them.
    public func highlights(in range: NSRange) -> [Highlight] {
        guard let tree, let query = grammar.configuration.queries[.highlights] else { return [] }
        let cursor = query.execute(in: tree)
        cursor.setRange(range)
        let captures = cursor.resolve(with: .init(string: text))
            .flatMap(\.captures)
            .filter { $0.range.length > 0 }
            .sorted { ($0.range.location, -$0.range.length, $0.patternIndex) < ($1.range.location, -$1.range.length, $1.patternIndex) }
        var seen: Set<NSRange> = []
        return captures.compactMap { capture in
            guard seen.insert(capture.range).inserted, let kind = HighlightKind(capture: capture.nameComponents) else { return nil }
            return Highlight(range: capture.range, kind: kind)
        }
    }
}

/// Tree-sitter positions count rows by line feed and columns in bytes, two per UTF-16 unit.
struct LineStarts {
    private let starts: [Int]

    init(_ text: String) {
        var starts = [0]
        for (offset, unit) in text.utf16.enumerated() where unit == 0x0A {
            starts.append(offset + 1)
        }
        self.starts = starts
    }

    func point(at offset: Int) -> Point {
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        return Point(row: low, column: (offset - starts[low]) * 2)
    }
}
