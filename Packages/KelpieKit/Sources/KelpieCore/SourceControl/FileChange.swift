import Foundation

public enum ChangeStatus: String, Codable, Sendable {
    case added, modified, deleted, renamed, untracked, conflicted
}

public extension ChangeStatus {
    /// The letter the Source Control section and a review's file rows show.
    var letter: String {
        switch self {
        case .added: "A"
        case .modified: "M"
        case .deleted: "D"
        case .renamed: "R"
        case .untracked: "?"
        case .conflicted: "U"
        }
    }

    /// The word VoiceOver reads for the letter.
    var title: String {
        switch self {
        case .added: "Added"
        case .modified: "Modified"
        case .deleted: "Deleted"
        case .renamed: "Renamed"
        case .untracked: "Untracked"
        case .conflicted: "Conflicted"
        }
    }
}

public struct FileChange: Codable, Equatable, Sendable, Identifiable {
    /// Relative to the root of the worktree.
    public let path: String
    public let previousPath: String?
    public let status: ChangeStatus
    /// Nil for a binary file, which git does not count in lines.
    public let additions: Int?
    public let deletions: Int?

    public var id: String {
        path
    }

    public init(path: String, previousPath: String?, status: ChangeStatus, additions: Int?, deletions: Int?) {
        self.path = path
        self.previousPath = previousPath
        self.status = status
        self.additions = additions
        self.deletions = deletions
    }
}

public struct BranchCommit: Codable, Equatable, Sendable, Identifiable {
    public let hash: String
    public let author: String
    public let date: Date
    public let parents: [String]
    public let subject: String
    /// Empty for a merge, whose diff against its first parent is the other branch's work.
    public let files: [FileChange]

    public var id: String {
        hash
    }

    public var isMerge: Bool {
        parents.count > 1
    }

    public init(hash: String, author: String, date: Date, parents: [String], subject: String, files: [FileChange]) {
        self.hash = hash
        self.author = author
        self.date = date
        self.parents = parents
        self.subject = subject
        self.files = files
    }
}
