import Foundation

public struct FolderEntry: Equatable, Sendable {
    public let name: String
    public let path: String
    public let isFolder: Bool
    public let isIgnored: Bool
    /// A folder that holds nothing the tree would list, so it shows no disclosure arrow.
    public let isEmpty: Bool

    public init(name: String, path: String, isFolder: Bool, isIgnored: Bool = false, isEmpty: Bool = false) {
        self.name = name
        self.path = path
        self.isFolder = isFolder
        self.isIgnored = isIgnored
        self.isEmpty = isEmpty
    }
}

public struct ListedFile: Equatable, Sendable {
    /// Relative to the folder that was listed.
    public let path: String
    public let isIgnored: Bool

    public init(path: String, isIgnored: Bool) {
        self.path = path
        self.isIgnored = isIgnored
    }

    public var name: String {
        (path as NSString).lastPathComponent
    }
}

public struct FileListing: Equatable, Sendable {
    public let files: [ListedFile]
    /// False when the listing stopped at its limit.
    public let isComplete: Bool

    public init(files: [ListedFile], isComplete: Bool) {
        self.files = files
        self.isComplete = isComplete
    }
}

/// Lists the entries of one folder that the file tree shows, and every file under a folder for the filter.
public protocol FolderReading: Sendable {
    func entries(of folder: String) async -> [FolderEntry]
    func files(under root: String, includingIgnored: Bool) async -> FileListing
}
