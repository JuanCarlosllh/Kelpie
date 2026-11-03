import Foundation

/// tree-sitter misreads a hunk on its own, so each side is highlighted whole and every row takes the colours of its line.
enum DiffColours {
    private struct Side {
        let highlights: [Int: [Highlight]]
        let starts: [Int]
    }

    /// One side of a file: its highlights and its whole text.
    struct ColouredText {
        let highlights: [Highlight]
        let text: String?
    }

    static func highlights(for document: DiffDocument, old: [Highlight], oldText: String?, new: [Highlight], newText: String?) -> [Highlight] {
        highlights(
            in: document.rows.indices,
            of: document,
            old: ColouredText(highlights: old, text: oldText),
            new: ColouredText(highlights: new, text: newText),
        )
    }

    /// One file of a review, coloured on its own.
    static func highlights(for document: DiffDocument, file: Int, old: ColouredText, new: ColouredText) -> [Highlight] {
        guard document.fileRows.indices.contains(file) else { return [] }
        let end = file + 1 < document.fileRows.count ? document.fileRows[file + 1] : document.rows.count
        return highlights(in: document.fileRows[file] ..< end, of: document, old: old, new: new)
    }

    private static func highlights(in rows: Range<Int>, of document: DiffDocument, old: ColouredText, new: ColouredText) -> [Highlight] {
        let oldLines = lines(old.highlights, in: old.text)
        let newLines = lines(new.highlights, in: new.text)
        return rows.flatMap { index -> [Highlight] in
            let row = document.rows[index]
            let (source, number): (Side?, Int?) = switch row.kind {
            case .file, .note, .header: (nil, nil)
            case .removed: (oldLines, row.oldNumber)
            case .context, .added: (newLines, row.newNumber)
            }
            guard let source, let number, source.starts.indices.contains(number - 1) else { return [] }
            let lineStart = source.starts[number - 1]
            let line = NSRange(location: lineStart, length: row.text.utf16.count)
            return (source.highlights[number - 1] ?? []).compactMap { highlight in
                let clipped = NSIntersectionRange(highlight.range, line)
                guard clipped.length > 0 else { return nil }
                return Highlight(range: NSRange(location: clipped.location - lineStart + document.starts[index], length: clipped.length), kind: highlight.kind)
            }
        }
    }

    /// Highlights by the zero-based lines they touch, in paint order, and where each line starts.
    private static func lines(_ highlights: [Highlight], in text: String?) -> Side {
        guard let text else { return Side(highlights: [:], starts: []) }
        var starts = [0]
        for (offset, unit) in text.utf16.enumerated() where unit == 0x0A {
            starts.append(offset + 1)
        }
        var byLine: [Int: [Highlight]] = [:]
        for highlight in highlights {
            var line = lineIndex(of: highlight.range.location, in: starts)
            while line < starts.count, starts[line] < NSMaxRange(highlight.range) {
                byLine[line, default: []].append(highlight)
                line += 1
            }
        }
        return Side(highlights: byLine, starts: starts)
    }

    private static func lineIndex(of offset: Int, in starts: [Int]) -> Int {
        var low = 0
        var high = starts.count
        while low < high {
            let middle = (low + high) / 2
            if starts[middle] <= offset { low = middle + 1 } else { high = middle }
        }
        return max(0, low - 1)
    }
}
