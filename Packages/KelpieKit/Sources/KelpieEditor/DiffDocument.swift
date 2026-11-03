import Foundation
import KelpieCore

struct DiffRow: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// The empty row a side shows beside a line that only the other side has.
        case file, note, header, context, added, removed, filler
    }

    let kind: Kind
    /// The index of the file the row belongs to.
    let file: Int
    let oldNumber: Int?
    let newNumber: Int?
    let text: String
    /// The changed words of a paired line, in UTF-16 offsets from the row's start.
    let words: [NSRange]

    init(kind: Kind, file: Int, oldNumber: Int?, newNumber: Int?, text: String, words: [NSRange] = []) {
        self.kind = kind
        self.file = file
        self.oldNumber = oldNumber
        self.newNumber = newNumber
        self.text = text
        self.words = words
    }
}

public enum DiffSide: Equatable, Sendable {
    case old, new
}

/// The text a review shows: per file, a row with its path, then a header row per hunk and its lines, or a note on why there are none.
public struct DiffDocument: Equatable, Sendable {
    public static let showFile = "Show this file"

    let rows: [DiffRow]
    let text: String
    /// The UTF-16 offset where each row starts.
    let starts: [Int]
    /// The row where each file starts.
    public let fileRows: [Int]
    public let paths: [String]
    /// Nil for a unified review.
    public let side: DiffSide?

    public init(files: [FileDiff], more: Int) {
        self = DiffDocuments(files: files, more: more).unified
    }

    init(rows: [DiffRow], fileRows: [Int], paths: [String], side: DiffSide?) {
        self.rows = rows
        self.fileRows = fileRows
        self.paths = paths
        self.side = side
        var starts: [Int] = []
        var offset = 0
        for row in rows {
            starts.append(offset)
            offset += row.text.utf16.count + 1
        }
        self.starts = starts
        text = rows.map { $0.text + "\n" }.joined()
    }

    /// The row that holds a UTF-16 offset.
    func row(at offset: Int) -> Int {
        var low = 0
        var high = starts.count
        while low < high {
            let middle = (low + high) / 2
            if starts[middle] <= offset { low = middle + 1 } else { high = middle }
        }
        return max(0, low - 1)
    }

    /// A row's text and its line feed.
    func range(ofRow index: Int) -> NSRange {
        NSRange(location: starts[index], length: rows[index].text.utf16.count + 1)
    }

    /// The file whose rows hold a UTF-16 offset.
    public func file(at offset: Int) -> Int {
        rows.isEmpty ? 0 : rows[row(at: offset)].file
    }
}
