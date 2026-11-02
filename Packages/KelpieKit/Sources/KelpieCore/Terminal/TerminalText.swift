public struct TerminalText: Codable, Equatable, Sendable {
    public static let maxBytes = 8 * 1024 * 1024

    public let text: String
    public let truncated: Bool

    public init(text: String, truncated: Bool) {
        self.text = text
        self.truncated = truncated
    }

    public init(_ full: String, lines: Int?, maxBytes: Int = Self.maxBytes) {
        var rows = full.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map(Substring.init)
        while let last = rows.last, last.allSatisfy(\.isWhitespace) {
            rows.removeLast()
        }
        if let lines { rows = Array(rows.suffix(lines)) }

        var start = rows.endIndex
        var size = 0
        while start > rows.startIndex {
            let next = rows[start - 1].utf8.count + (start == rows.endIndex ? 0 : 1)
            guard size + next <= maxBytes else { break }
            size += next
            start -= 1
        }
        if start == rows.endIndex, let last = rows.last {
            self.init(text: Self.tail(of: last, maxBytes: maxBytes), truncated: true)
        } else {
            self.init(text: rows[start...].joined(separator: "\n"), truncated: start > rows.startIndex)
        }
    }

    private static func tail(of row: Substring, maxBytes: Int) -> String {
        var index = row.endIndex
        var bytes = 0
        while index > row.startIndex {
            let previous = row.index(before: index)
            let count = row[previous ..< index].utf8.count
            guard bytes + count <= maxBytes else { break }
            bytes += count
            index = previous
        }
        return String(row[index...])
    }
}
