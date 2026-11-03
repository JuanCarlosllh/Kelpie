public protocol ChangeReading: Sendable {
    func changes(in folder: String) async throws(ChangeError) -> SpaceChanges
    /// Every file of the target's scope, with a fixed number of git processes whatever the file count.
    func review(of target: DiffTarget, options: DiffOptions) async throws(ChangeError) -> ScopeReview
    /// `file` is relative to the review's root.
    func diff(of file: String, in target: DiffTarget, options: DiffOptions) async throws(ChangeError) -> FileDiff
    func folders(of folder: String) async throws(ChangeError) -> RepositoryFolders
    /// The paths that git ignores. A path git cannot judge counts as not ignored, so a change is never missed.
    func ignored(_ paths: [String], in root: String) async -> Set<String>
    /// The file's text where its branch left main, or nil when the branch added it.
    func base(ofFile path: String) async throws(ChangeError) -> String?
    /// Compares a base with a buffer that may not be saved yet.
    func marks(between base: String, and text: String) async throws(ChangeError) -> [LineMark]
}

/// What to watch for a space: its working files, and the git folder where its HEAD, index and logs live.
public struct RepositoryFolders: Equatable, Sendable {
    public let root: String
    public let gitDir: String

    public init(root: String, gitDir: String) {
        self.root = root
        self.gitDir = gitDir
    }
}

public enum ChangeError: Error, Equatable, CustomStringConvertible {
    case notRepository
    case noCommits
    /// A rebase or an amend left the commit behind, or it never was on this branch.
    case notOnBranch
    case timedOut
    case failed

    public var description: String {
        switch self {
        case .notRepository: "the folder is not in a git repository"
        case .noCommits: "the repository has no commits yet"
        case .notOnBranch: "the commit is no longer on this branch"
        case .timedOut: "git did not answer in time, see scripts/logs.sh"
        case .failed: "git failed, see scripts/logs.sh"
        }
    }
}

/// The branch the work is compared with, and where the work left it.
public struct ChangeBase: Equatable, Sendable {
    /// `main`, `master` or their `origin/` copy, whichever is newer.
    public let name: String
    public let mergeBase: String

    public init(name: String, mergeBase: String) {
        self.name = name
        self.mergeBase = mergeBase
    }
}

/// A git command that stopped half way and waits for the user, as git's own prompt names it.
public enum GitOperation: String, Codable, Sendable {
    case rebase, merge, cherryPick, revert, bisect
}

/// One read of a space, every list taken at `head`.
public struct SpaceChanges: Equatable, Sendable {
    public let head: String
    /// Nil on a detached HEAD.
    public let branch: String?
    /// Nil without a main or master branch.
    public let base: ChangeBase?
    public let uncommitted: [FileChange]
    /// Newest first, at most `GitChanges.commitLimit`.
    public let commits: [BranchCommit]
    public let commitCount: Int
    public let branchFiles: [FileChange]
    public let operation: GitOperation?

    public init(
        head: String,
        branch: String?,
        base: ChangeBase?,
        uncommitted: [FileChange],
        commits: [BranchCommit],
        commitCount: Int,
        branchFiles: [FileChange],
        operation: GitOperation? = nil,
    ) {
        self.head = head
        self.branch = branch
        self.base = base
        self.uncommitted = uncommitted
        self.commits = commits
        self.commitCount = commitCount
        self.branchFiles = branchFiles
        self.operation = operation
    }
}
