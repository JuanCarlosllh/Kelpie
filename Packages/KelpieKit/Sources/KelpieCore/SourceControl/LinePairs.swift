import Foundation

/// One row of a side-by-side review: a context line on both sides, or a removed line beside the added line that replaced it.
public struct LinePair: Equatable, Sendable {
    public let old: DiffLine?
    public let new: DiffLine?
    public let oldWords: [NSRange]
    public let newWords: [NSRange]

    public var isChange: Bool {
        old?.kind != .context
    }
}

public extension Hunk {
    /// Each run between context lines pairs its removed and added lines by position.
    var pairs: [LinePair] {
        var pairs: [LinePair] = []
        var removed: [DiffLine] = []
        var added: [DiffLine] = []
        func endRun() {
            for index in 0 ..< max(removed.count, added.count) {
                let old = removed.indices.contains(index) ? removed[index] : nil
                let new = added.indices.contains(index) ? added[index] : nil
                let words = old.flatMap { old in new.map { WordDiff.changes(old: old.text, new: $0.text) } } ?? (old: [], new: [])
                pairs.append(LinePair(old: old, new: new, oldWords: words.old, newWords: words.new))
            }
            removed = []
            added = []
        }
        for line in lines {
            switch line.kind {
            case .removed: removed.append(line)
            case .added: added.append(line)
            case .context:
                endRun()
                pairs.append(LinePair(old: line, new: line, oldWords: [], newWords: []))
            }
        }
        endRun()
        return pairs
    }
}
