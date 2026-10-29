public protocol WorktreeManaging: Sendable {
    func list(in folder: String) async throws(WorktreeError) -> [Worktree]
    func add(at path: String, in folder: String) async throws(WorktreeError)
}

public enum WorktreeError: Error, Equatable, CustomStringConvertible {
    case notRepository
    case noMainBranch
    case folderExists
    case folderNotCreated
    case busy
    case gitFailed
    case timedOut

    public var description: String {
        switch self {
        case .notRepository: "the project is not a git repository"
        case .noMainBranch: "the repository has no main or master branch"
        case .folderExists: "a folder with this name already exists"
        case .folderNotCreated: "the worktree folder could not be created, see scripts/logs.sh"
        case .busy: "a worktree is being created in this project"
        case .gitFailed: "git failed, see scripts/logs.sh"
        case .timedOut: "git did not answer in time, see scripts/logs.sh"
        }
    }
}
