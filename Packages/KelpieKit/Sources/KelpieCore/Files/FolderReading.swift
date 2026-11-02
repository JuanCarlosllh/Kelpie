public struct FolderEntry: Equatable, Sendable {
    public let name: String
    public let path: String
    public let isFolder: Bool

    public init(name: String, path: String, isFolder: Bool) {
        self.name = name
        self.path = path
        self.isFolder = isFolder
    }
}

/// Lists the entries of one folder that the file tree shows.
public protocol FolderReading: Sendable {
    func entries(of folder: String) async -> [FolderEntry]
}
