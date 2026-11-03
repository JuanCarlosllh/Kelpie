import Foundation
import KelpieCore

struct DiffRow: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case file, note, header, context, added, removed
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

    public init(files: [FileDiff], more: Int) {
        var rows: [DiffRow] = []
        var fileRows: [Int] = []
        for (index, file) in files.enumerated() {
            fileRows.append(rows.count)
            rows.append(DiffRow(kind: .file, file: index, oldNumber: nil, newNumber: nil, text: Self.title(file.change)))
            if case let .hunks(hunks) = file.body {
                rows += Self.rows(hunks, file: index)
            } else {
                rows.append(DiffRow(kind: .note, file: index, oldNumber: nil, newNumber: nil, text: Self.note(file.body)))
            }
        }
        if more > 0 {
            rows.append(DiffRow(kind: .note, file: max(0, files.count - 1), oldNumber: nil, newNumber: nil, text: "\(more) more files not shown."))
        }
        self.init(rows: rows, fileRows: fileRows, paths: files.map(\.change.path))
    }

    private init(rows: [DiffRow], fileRows: [Int], paths: [String]) {
        self.rows = rows
        self.fileRows = fileRows
        self.paths = paths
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

    /// Each run shows its removed lines, then its added lines, as git prints them.
    private static func rows(_ hunks: [Hunk], file: Int) -> [DiffRow] {
        hunks.flatMap { hunk in
            var rows = [DiffRow(kind: .header, file: file, oldNumber: nil, newNumber: nil, text: header(hunk))]
            var added: [DiffRow] = []
            for pair in hunk.pairs {
                guard pair.isChange else {
                    rows += added
                    added = []
                    if let line = pair.old { rows.append(row(line, file: file, words: [])) }
                    continue
                }
                if let line = pair.old { rows.append(row(line, file: file, words: pair.oldWords)) }
                if let line = pair.new { added.append(row(line, file: file, words: pair.newWords)) }
            }
            return rows + added
        }
    }

    private static func row(_ line: DiffLine, file: Int, words: [NSRange]) -> DiffRow {
        DiffRow(kind: kind(line.kind), file: file, oldNumber: line.oldNumber, newNumber: line.newNumber, text: line.text, words: words)
    }

    private static func title(_ change: FileChange) -> String {
        let path = change.previousPath.map { "\($0) to \(change.path)" } ?? change.path
        guard let additions = change.additions, let deletions = change.deletions else { return "\(change.status.letter)  \(path)" }
        return "\(change.status.letter)  \(path)  +\(additions) −\(deletions)"
    }

    private static func note(_ body: DiffBody) -> String {
        switch body {
        case .binary: "Binary file, not shown."
        case .tooLarge: "Larger than 8 MiB, not shown."
        case .notUTF8: "Not UTF-8 text, not shown."
        case .noTextChanges, .hunks: "No text changes."
        case .leftOut: "Not loaded, the review is full. \(showFile)"
        }
    }

    private static func header(_ hunk: Hunk) -> String {
        let header = "@@ -\(hunk.oldStart),\(hunk.oldCount) +\(hunk.newStart),\(hunk.newCount) @@"
        return hunk.context.isEmpty ? header : "\(header) \(hunk.context)"
    }

    private static func kind(_ kind: DiffLine.Kind) -> DiffRow.Kind {
        switch kind {
        case .context: .context
        case .added: .added
        case .removed: .removed
        }
    }
}
