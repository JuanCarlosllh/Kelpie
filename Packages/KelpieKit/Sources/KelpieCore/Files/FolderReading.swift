public struct FolderEntry: Equatable, Sendable {
    public let name: String
    public let path: String
    public let isFolder: Bool
    public let isIgnored: Bool

    public init(name: String, path: String, isFolder: Bool, isIgnored: Bool = false) {
        self.name = name
        self.path = path
        self.isFolder = isFolder
        self.isIgnored = isIgnored
    }
}

/// Lists the entries of one folder that the file tree shows.
public protocol FolderReading: Sendable {
    func entries(of folder: String) async -> [FolderEntry]
}
