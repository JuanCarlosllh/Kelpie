public enum DiffScope: Equatable, Hashable, Sendable {
    /// The working folder against HEAD, staged and unstaged together.
    case uncommitted
    /// The working folder against where the branch left main.
    case branch
    /// One commit against its first parent.
    case commit(String)
}

public struct DiffTarget: Equatable, Hashable, Sendable {
    public let root: String
    /// Relative to `root`.
    public let path: String
    public let scope: DiffScope

    public init(root: String, path: String, scope: DiffScope) {
        self.root = root
        self.path = path
        self.scope = scope
    }
}
