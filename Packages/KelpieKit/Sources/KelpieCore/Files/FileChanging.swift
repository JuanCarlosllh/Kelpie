/// Changes entries on disk for the Files section. Each change returns the path it created.
public protocol FileChanging: Sendable {
    func createFile(in folder: String) async throws(FileChangeError) -> String
    func createFolder(in folder: String) async throws(FileChangeError) -> String
    func rename(_ path: String, to name: String) async throws(FileChangeError) -> String
    func duplicate(_ path: String) async throws(FileChangeError) -> String
    func move(_ paths: [String], into folder: String) async throws(FileChangeError) -> [String]
    /// Returns where the entry landed in the Trash, or nil when the system does not say.
    @discardableResult
    func trash(_ path: String) async throws(FileChangeError) -> String?
}

public enum FileChangeError: Error, Equatable, CustomStringConvertible {
    case emptyName
    case slashInName
    case reservedName(String)
    case nameTaken(String)
    case missing(String)
    case failed(String)
    case partlyMoved([String], reason: String)

    public var description: String {
        switch self {
        case .emptyName: "the name is empty"
        case .slashInName: "a name cannot contain a slash"
        case let .reservedName(name): "\(name) is not a valid name"
        case let .nameTaken(name): "\(name) already exists in this folder"
        case let .missing(path): "\(path) no longer exists"
        case let .failed(reason): reason
        case let .partlyMoved(moved, reason): "\(reason), after moving \(moved.joined(separator: ", "))"
        }
    }
}
