import Foundation

/// The UTF-16 offset where each line starts, kept in step with edits instead of rescanning the text.
struct LineStarts: Equatable {
    private(set) var starts: [Int]

    init(_ text: String) {
        var starts = [0]
        for (offset, unit) in text.utf16.enumerated() where unit == 0x0A {
            starts.append(offset + 1)
        }
        self.starts = starts
    }

    var count: Int {
        starts.count
    }

    /// The zero-based line that holds `offset`.
    func line(at offset: Int) -> Int {
        firstStart(after: offset) - 1
    }

    /// `range` is in the text before the edit. A line feed at `p` starts a line at `p + 1`, so starts in `(location, end]` go with it.
    mutating func replace(_ range: NSRange, with inserted: String) {
        let first = firstStart(after: range.location)
        let last = firstStart(after: NSMaxRange(range))
        var added: [Int] = []
        for (offset, unit) in inserted.utf16.enumerated() where unit == 0x0A {
            added.append(range.location + offset + 1)
        }
        let delta = inserted.utf16.count - range.length
        starts.replaceSubrange(first ..< last, with: added)
        for index in (first + added.count) ..< starts.count {
            starts[index] += delta
        }
    }

    /// The length of the longest line without its line feed, where `length` is the length of the whole text.
    func longestLine(length: Int) -> Int {
        longestLine(in: 0 ..< starts.count, length: length)
    }

    func longestLine(touching range: NSRange, length: Int) -> Int {
        longestLine(in: line(at: range.location) ..< line(at: NSMaxRange(range)) + 1, length: length)
    }

    private func longestLine(in lines: Range<Int>, length: Int) -> Int {
        lines.map { index in (index + 1 < starts.count ? starts[index + 1] - 1 : length) - starts[index] }.max() ?? 0
    }

    private func firstStart(after offset: Int) -> Int {
        var low = 0
        var high = starts.count
        while low < high {
            let middle = (low + high) / 2
            if starts[middle] <= offset { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
