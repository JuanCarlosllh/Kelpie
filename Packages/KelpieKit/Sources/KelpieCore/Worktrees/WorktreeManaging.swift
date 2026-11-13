public protocol WorktreeManaging: Sendable {
    func list(in folder: String) async throws(WorktreeError) -> [Worktree]
    func add(at path: String, branch: String, in folder: String) async throws(WorktreeError)
    func deletion(of path: String, in folder: String) async throws(WorktreeError) -> WorktreeDeletion
    func delete(at path: String, in folder: String, branches: [String]) async throws(WorktreeError)
    /// Brings origin's main up to date, so a pull request merged on the remote counts as merged. Returns false when it could not.
    func fetchMain(in folder: String) async -> Bool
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

    public var description: String {
        switch self {
        case .notRepository: "the project is not a git repository"
        case .noMainBranch: "the repository has no main or master branch"
        case .folderExists: "a folder with this name already exists"
        case .folderNotCreated: "the worktree folder could not be created, see scripts/logs.sh"
        case .busy: "git is changing the worktrees of this project"
        case .gitFailed: "git failed, see scripts/logs.sh"
        case .timedOut: "git did not answer in time, see scripts/logs.sh"
        case .locked: "the worktree is locked, run git worktree unlock first"
        case .losesWork: "the worktree has uncommitted changes or unmerged branches, pass force=true to delete them"
        case .branchesKept: "the worktree was deleted, but git kept a branch, see scripts/logs.sh"
        case .invalidBranch: "the name is not a valid git branch name"
        case .branchExists: "a branch with this name already exists"
        case let .branchConflict(existing, new): "the branch \(existing) already exists, so git cannot create \(new)"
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
