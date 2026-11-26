public protocol WorktreeManaging: Sendable {
    func list(in folder: String) async throws(WorktreeError) -> [Worktree]
    /// A start on origin is fetched first. A failed fetch starts at the last fetched commit.
    func add(at path: String, start: WorktreeStart, checkout: WorktreeCheckout, in folder: String) async throws(WorktreeError) -> WorktreeAddition
    func deletion(of path: String, in folder: String) async throws(WorktreeError) -> WorktreeDeletion
    func delete(at path: String, in folder: String, branches: [String], unlocking: Bool) async throws(WorktreeError)
    /// Brings origin's main up to date, so a pull request merged on the remote counts as merged. Returns false when it could not.
    func fetchMain(in folder: String) async -> Bool
    func fetch(_ branch: String, in folder: String) async -> Bool
    /// `origin/NAME` for origin's default branch, or the local main or master without origin.
    func defaultBase(in folder: String) async throws(WorktreeError) -> String
    /// Local branches and branches of origin, from local refs only.
    func branches(in folder: String) async throws(WorktreeError) -> [ListedBranch]
    /// The folders right below `parent` in the tree of a local branch or `origin/NAME`, as paths from the root.
    func folders(of base: String, under parent: String, in folder: String) async throws(WorktreeError) -> [String]
    /// The top of the git checkout that holds `file`, or nil outside git.
    func checkout(holding file: String) async -> String?
}

public extension WorktreeManaging {
    func checkout(holding _: String) async -> String? {
        nil
    }
}

public enum WorktreeError: Error, Equatable, CustomStringConvertible {
    case notRepository
    case noMainBranch
    case folderExists
    case folderNotCreated
    case busy
    case gitFailed
    case timedOut
    case locked
    case losesWork
    case branchesKept
    case invalidBranch
    case branchExists
    case branchConflict(existing: String, new: String)
    case unknownBase(String)
    case unknownBranch(String)
    case checkedOut(branch: String, worktree: String)
    case unknownFolder(String)

    public var description: String {
        switch self {
        case .notRepository: "the project is not a git repository"
        case .noMainBranch: "the repository has no main or master branch"
        case .folderExists: "a folder with this name already exists"
        case .folderNotCreated: "the worktree folder could not be created, see scripts/logs.sh"
        case .busy: "git is changing the worktrees of this project"
        case .gitFailed: "git failed, see scripts/logs.sh"
        case .timedOut: "git did not answer in time, see scripts/logs.sh"
        case .locked: "the worktree is locked, pass force=true to unlock and delete it"
        case .losesWork: "the worktree has uncommitted changes or unmerged branches, pass force=true to delete them"
        case .branchesKept: "the worktree was deleted, but git kept a branch, see scripts/logs.sh"
        case .invalidBranch: "the name is not a valid git branch name"
        case .branchExists: "a branch with this name already exists"
        case let .branchConflict(existing, new): "the branch \(existing) already exists, so git cannot create \(new)"
        case let .unknownBase(base): "there is no branch \(base) to start from, give a local branch or origin/NAME"
        case let .unknownBranch(branch): "there is no branch \(branch), give a local branch or origin/NAME"
        case let .checkedOut(branch, worktree): "the branch \(branch) is checked out in \(worktree)"
        case let .unknownFolder(folder): "the base has no folder \(folder) to check out"
        }
    }

    /// Git keeps branches as files, so ACME-12 and ACME-12/slug cannot both exist.
    public static func conflict(creating branch: String, among existing: [String]) -> WorktreeError? {
        let new = branch.lowercased()
        let blocking = existing.first {
            let other = $0.lowercased()
            return other != new && (new.hasPrefix("\(other)/") || other.hasPrefix("\(new)/"))
        }
        return blocking.map { .branchConflict(existing: $0, new: branch) }
    }
}
