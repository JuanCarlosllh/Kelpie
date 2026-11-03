public struct DiffLine: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case context, added, removed
    }

    public let kind: Kind
    public let oldNumber: Int?
    public let newNumber: Int?
    public let text: String
    public let noNewlineAtEnd: Bool

    public init(kind: Kind, oldNumber: Int?, newNumber: Int?, text: String, noNewlineAtEnd: Bool = false) {
        self.kind = kind
        self.oldNumber = oldNumber
        self.newNumber = newNumber
        self.text = text
        self.noNewlineAtEnd = noNewlineAtEnd
    }

    func withNoNewlineAtEnd() -> DiffLine {
        DiffLine(kind: kind, oldNumber: oldNumber, newNumber: newNumber, text: text, noNewlineAtEnd: true)
    }
}

public struct Hunk: Equatable, Sendable {
    public let oldStart: Int
    public let oldCount: Int
    public let newStart: Int
    public let newCount: Int
    /// The enclosing declaration git prints after the second `@@`, or empty.
    public let context: String
    public let lines: [DiffLine]

    public init(oldStart: Int, oldCount: Int, newStart: Int, newCount: Int, context: String, lines: [DiffLine]) {
        self.oldStart = oldStart
        self.oldCount = oldCount
        self.newStart = newStart
        self.newCount = newCount
        self.context = context
        self.lines = lines
    }
}

/// What a diff tab can show for one file in one scope.
public enum DiffBody: Equatable, Sendable {
    case hunks([Hunk])
    case binary
    case tooLarge
    case notUTF8
    /// A revert, a mode change or a pure rename.
    case noTextChanges
    /// The review was full before it reached this file.
    case leftOut
    /// Whitespace is ignored, and the file changed nothing else.
    case whitespaceOnly
}

public struct FileDiff: Equatable, Sendable {
    public let change: FileChange
    public let body: DiffBody
    /// The whole old and new files, so each side colours as part of its file. Nil for a side that does not exist or cannot be shown.
    public let oldText: String?
    public let newText: String?
    /// The hunks with whitespace, so the review text stays a patch that git apply takes. Nil when whitespace counts.
    public let patchHunks: [Hunk]?

    public init(change: FileChange, body: DiffBody, oldText: String?, newText: String?, patchHunks: [Hunk]? = nil) {
        self.change = change
        self.body = body
        self.oldText = oldText
        self.newText = newText
        self.patchHunks = patchHunks
    }
}

/// Every file of a review in section order, and how many past the file limit it shows no rows for.
public struct ScopeReview: Equatable, Sendable {
    public let files: [FileDiff]
    public let more: Int

    public init(files: [FileDiff], more: Int) {
        self.files = files
        self.more = more
    }
}
