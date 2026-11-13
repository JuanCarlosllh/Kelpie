public struct FilesFilterRequest: Equatable, Sendable {
    public let query: String

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "query")
        query = arguments["query"] ?? ""
    }
}

public struct FilesCopyRequest: Equatable, Sendable {
    public let path: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path")
        path = try FilePaths.followed(arguments["path"], inside: root)
    }
}

public struct FilesTrashRequest: Equatable, Sendable {
    public let path: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path")
        path = try FilePaths.existing(arguments["path"], inside: root)
        guard path != FilePaths.resolve(root, inside: root) else { throw .invalidArguments("path cannot be the folder of the space") }
    }
}

public struct FilesDuplicateRequest: Equatable, Sendable {
    public let path: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path")
        path = try FilePaths.existing(arguments["path"], inside: root)
        guard path != FilePaths.resolve(root, inside: root) else { throw .invalidArguments("path cannot be the folder of the space") }
    }
}

public struct FilesNewRequest: Equatable, Sendable {
    public let folder: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path")
        guard let path = arguments["path"] else {
            folder = root
            return
        }
        folder = try FilePaths.existing(path, inside: root)
        guard Folder.exists(folder) else { throw .invalidArguments("path must be a folder") }
    }
}

public struct FilesCopyPathRequest: Equatable, Sendable {
    public let text: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        var rest = arguments
        let isRelative = try rest.takeFlag("relative")
        try rest.rejectUnknown(allowing: "path")
        let path = try FilePaths.followed(rest["path"], inside: root)
        text = isRelative ? FilePaths.relative(path, to: root) ?? path : path
    }
}

public struct FilesRenameRequest: Equatable, Sendable {
    public let path: String
    public let name: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "name")
        path = try FilePaths.existing(arguments["path"], inside: root)
        guard path != FilePaths.resolve(root, inside: root) else { throw .invalidArguments("path cannot be the folder of the space") }
        guard let name = arguments["name"] else { throw .invalidArguments("name is required") }
        self.name = name
    }
}

/// Only an editor from the table, so the socket can never launch an arbitrary app on the folder.
public struct FilesOpenWithRequest: Equatable, Sendable {
    public let editor: ExternalEditor
    public let path: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "app", "path")
        guard let app = arguments["app"] else { throw .invalidArguments("app is required") }
        guard let editor = ExternalEditors.editor(id: app) else {
            throw .invalidArguments("\(app) is not an editor Kelpie knows; use a bundle ID such as dev.zed.Zed")
        }
        self.editor = editor
        path = try arguments["path"].map { path throws(CommandError) in try FilePaths.followed(path, inside: root) } ?? root
    }
}

public struct FilesShowInFinderRequest: Equatable, Sendable {
    /// Nil shows the folder of the space rather than selecting it in its parent.
    public let path: String?

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path")
        path = try arguments["path"].map { path throws(CommandError) in try FilePaths.followed(path, inside: root) }
    }
}

public struct FilesOpenInBrowserRequest: Equatable, Sendable {
    public let page: LocalPage

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path")
        let path = try FilePaths.followed(arguments["path"], inside: root)
        guard File.exists(path), let page = LocalPage(file: path, in: root) else { throw .invalidArguments("path must be a file") }
        self.page = page
    }
}
