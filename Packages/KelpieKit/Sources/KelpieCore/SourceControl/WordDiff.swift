import Foundation

/// The words that changed between a removed line and the added line paired with it, as UTF-16 ranges of each line.
public enum WordDiff {
    static let tokenLimit = 200

    private struct Token {
        let text: Substring
        let range: NSRange
        let isSpace: Bool
    }

    private enum Kind {
        case word, space, other

        init(_ character: Character) {
            if character.isWhitespace {
                self = .space
            } else if character.isLetter || character.isNumber || character == "_" {
                self = .word
            } else {
                self = .other
            }
        }
    }

    /// Lines that keep less than half of their text read as rewritten whole, so they get no marks.
    public static func changes(old: String, new: String) -> (old: [NSRange], new: [NSRange]) {
        let before = tokens(old)
        let after = tokens(new)
        guard before.count <= tokenLimit, after.count <= tokenLimit else { return ([], []) }
        var removed = IndexSet()
        var inserted = IndexSet()
        for change in after.map(\.text).difference(from: before.map(\.text)) {
            switch change {
            case let .remove(offset, _, _): removed.insert(offset)
            case let .insert(offset, _, _): inserted.insert(offset)
            }
        }
        guard keepsHalf(before, except: removed), keepsHalf(after, except: inserted) else { return ([], []) }
        return (ranges(of: removed, in: before), ranges(of: inserted, in: after))
    }

    /// Runs of letters, digits and underscores, runs of whitespace, and any other character alone.
    private static func tokens(_ line: String) -> [Token] {
        var tokens: [Token] = []
        var start = line.startIndex
        var offset = 0
        while start < line.endIndex {
            let kind = Kind(line[start])
            var end = line.index(after: start)
            while kind != .other, end < line.endIndex, Kind(line[end]) == kind {
                end = line.index(after: end)
            }
            let text = line[start ..< end]
            tokens.append(Token(text: text, range: NSRange(location: offset, length: text.utf16.count), isSpace: kind == .space))
            offset += text.utf16.count
            start = end
        }
        return tokens
    }

    private static func keepsHalf(_ tokens: [Token], except changed: IndexSet) -> Bool {
        var total = 0
        var kept = 0
        for (index, token) in tokens.enumerated() where !token.isSpace {
            total += token.range.length
            if !changed.contains(index) { kept += token.range.length }
        }
        return kept * 2 >= total
    }

    private static func ranges(of changed: IndexSet, in tokens: [Token]) -> [NSRange] {
        var ranges: [NSRange] = []
        var previous: Int?
        for index in changed {
            if let previous, tokens[(previous + 1) ..< index].allSatisfy(\.isSpace) {
                ranges[ranges.count - 1] = NSUnionRange(ranges[ranges.count - 1], tokens[index].range)
            } else {
                ranges.append(tokens[index].range)
            }
            previous = index
        }
        return ranges
    }
}
