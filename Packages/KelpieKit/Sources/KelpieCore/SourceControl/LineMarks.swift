/// A gutter mark for lines the branch added, changed or removed, from a diff without context.
public struct LineMark: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case added, changed, removed
    }

    public let kind: Kind
    /// The first new line, from 1. A removal sits below this line, and 0 is above the first.
    public let line: Int
    /// New lines covered, 0 for a removal.
    public let count: Int
    /// The lines the base had there, for the popover.
    public let oldLines: [String]

    public init(kind: Kind, line: Int, count: Int, oldLines: [String]) {
        self.kind = kind
        self.line = line
        self.count = count
        self.oldLines = oldLines
    }
}

public enum LineMarks {
    /// Each hunk of a `-U0` diff is one mark.
    public static func marks(from hunks: [Hunk]) -> [LineMark] {
        hunks.map { hunk in
            let old = hunk.lines.filter { $0.kind == .removed }.map(\.text)
            let kind: LineMark.Kind = hunk.oldCount == 0 ? .added : hunk.newCount == 0 ? .removed : .changed
            return LineMark(kind: kind, line: hunk.newStart, count: hunk.newCount, oldLines: old)
        }
    }
}
