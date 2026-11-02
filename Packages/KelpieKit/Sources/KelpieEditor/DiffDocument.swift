import Foundation
import KelpieCore

struct DiffRow: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case header, context, added, removed
    }

    let kind: Kind
    let oldNumber: Int?
    let newNumber: Int?
    let text: String
}

/// The text a diff tab shows: a header row per hunk, then its lines, one row each.
struct DiffDocument: Equatable, Sendable {
    let rows: [DiffRow]
    let text: String
    /// The UTF-16 offset where each row starts.
    let starts: [Int]

    init(hunks: [Hunk]) {
        rows = hunks.flatMap { hunk in
            [DiffRow(kind: .header, oldNumber: nil, newNumber: nil, text: Self.header(hunk))] + hunk.lines.map { line in
                DiffRow(kind: Self.kind(line.kind), oldNumber: line.oldNumber, newNumber: line.newNumber, text: line.text)
            }
        }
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
