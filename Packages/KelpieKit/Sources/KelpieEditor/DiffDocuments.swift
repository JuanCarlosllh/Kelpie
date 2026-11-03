import Foundation
import KelpieCore

/// A review in both layouts. The two sides of a split review hold the same rows, so a pair sits at one index on both.
public struct DiffDocuments: Equatable, Sendable {
    public let unified: DiffDocument
    public let old: DiffDocument
    public let new: DiffDocument

    public init(files: [FileDiff], more: Int) {
        var rows = Rows()
        for (index, file) in files.enumerated() {
            rows.startFile()
            rows.onBoth(DiffRow(kind: .file, file: index, oldNumber: nil, newNumber: nil, text: Self.title(file.change)))
            guard case let .hunks(hunks) = file.body else {
                rows.onBoth(DiffRow(kind: .note, file: index, oldNumber: nil, newNumber: nil, text: Self.note(file.body)))
                continue
            }
            for hunk in hunks {
                rows.onBoth(DiffRow(kind: .header, file: index, oldNumber: nil, newNumber: nil, text: Self.header(hunk)))
                rows.add(hunk.pairs, file: index)
            }
        }
        if more > 0 {
            rows.onBoth(DiffRow(kind: .note, file: max(0, files.count - 1), oldNumber: nil, newNumber: nil, text: "\(more) more files not shown."))
        }
        let paths = files.map(\.change.path)
        unified = DiffDocument(rows: rows.unified, fileRows: rows.unifiedFileRows, paths: paths, side: nil)
        old = DiffDocument(rows: rows.old, fileRows: rows.sideFileRows, paths: paths, side: .old)
        new = DiffDocument(rows: rows.new, fileRows: rows.sideFileRows, paths: paths, side: .new)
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
        case .whitespaceOnly: "Only whitespace changed."
        case .leftOut: "Not loaded, the review is full. \(DiffDocument.showFile)"
        }
    }

    private static func header(_ hunk: Hunk) -> String {
        let header = "@@ -\(hunk.oldStart),\(hunk.oldCount) +\(hunk.newStart),\(hunk.newCount) @@"
        return hunk.context.isEmpty ? header : "\(header) \(hunk.context)"
    }
}

/// The rows of all three documents, built in one pass so each hunk is paired once.
private struct Rows {
    var unified: [DiffRow] = []
    var old: [DiffRow] = []
    var new: [DiffRow] = []
    var unifiedFileRows: [Int] = []
    var sideFileRows: [Int] = []

    mutating func startFile() {
        unifiedFileRows.append(unified.count)
        sideFileRows.append(old.count)
    }

    /// Paths, notes and hunk headers read on the old side, facing an empty row of the same kind.
    mutating func onBoth(_ row: DiffRow) {
        unified.append(row)
        old.append(row)
        new.append(DiffRow(kind: row.kind, file: row.file, oldNumber: nil, newNumber: nil, text: ""))
    }

    /// Unified shows each run's removed lines, then its added lines, as git prints them.
    mutating func add(_ pairs: [LinePair], file: Int) {
        var added: [DiffRow] = []
        for pair in pairs {
            if !pair.isChange {
                unified += added
                added = []
            }
            if let line = pair.old {
                unified.append(Self.row(line, file: file, words: pair.oldWords))
                old.append(Self.row(line, file: file, words: pair.oldWords, side: .old))
            } else {
                old.append(Self.filler(file))
            }
            if let line = pair.new {
                if pair.isChange { added.append(Self.row(line, file: file, words: pair.newWords)) }
                new.append(Self.row(line, file: file, words: pair.newWords, side: .new))
            } else {
                new.append(Self.filler(file))
            }
        }
        unified += added
    }

    private static func row(_ line: DiffLine, file: Int, words: [NSRange], side: DiffSide? = nil) -> DiffRow {
        DiffRow(
            kind: kind(line.kind),
            file: file,
            oldNumber: side == .new ? nil : line.oldNumber,
            newNumber: side == .old ? nil : line.newNumber,
            text: line.text,
            words: words,
        )
    }

    private static func filler(_ file: Int) -> DiffRow {
        DiffRow(kind: .filler, file: file, oldNumber: nil, newNumber: nil, text: "")
    }

    private static func kind(_ kind: DiffLine.Kind) -> DiffRow.Kind {
        switch kind {
        case .context: .context
        case .added: .added
        case .removed: .removed
        }
    }
}
