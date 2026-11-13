public struct FilesFilterRequest: Equatable, Sendable {
    public let query: String

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "query")
        query = arguments["query"] ?? ""
    }
}

public struct FilesCopyRequest: Equatable, Sendable {
    public let paths: [String]

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "paths")
        paths = try FilePaths.listedFollowed(in: arguments, inside: root)
    }
}

/// Names entries below the folder of the space, for the commands that change each entry on its own.
public struct FilesEntryRequest: Equatable, Sendable {
    public let paths: [String]
    private let isListed: Bool

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "paths")
        paths = try FilePaths.listedBelow(in: arguments, root: root)
        isListed = arguments["paths"] != nil
    }

    /// A single `path` keeps its single answer, so callers from before `paths` read the same reply.
    public func answer(_ results: [String]) -> CommandOutput {
        isListed ? .paths(results) : .path(results.first ?? "")
    }
}

public typealias FilesDuplicateRequest = FilesEntryRequest

public struct FilesTrashRequest: Equatable, Sendable {
    public let paths: [String]

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "paths")
        paths = try FilePaths.outermost(FilePaths.listedBelow(in: arguments, root: root))
    }
}

public struct FilesMoveRequest: Equatable, Sendable {
    public let paths: [String]
    public let folder: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "paths", "into")
        paths = try FilePaths.outermost(FilePaths.listedBelow(in: arguments, root: root))
        guard let into = arguments["into"] else { throw .invalidArguments("into is required") }
        guard let folder = FilePaths.resolve(into, inside: root), Folder.exists(folder) else {
            throw .invalidArguments("into must be a folder inside the folder of the space")
        }
        guard FileDrop(moving: paths, into: folder) != .intoItself else {
            throw .invalidArguments("into cannot be a moved folder or lie inside one")
        }
        self.folder = folder
    }

    public var moving: [String] {
        FileDrop.leaving(paths, for: folder)
    }

    /// Every given path in its given order, at its new place when it moved.
    public func answer(moved: [String]) -> [String] {
        var moved = moved.makeIterator()
        return paths.map { FileDrop.sits($0, in: folder) ? $0 : moved.next() ?? $0 }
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
        try rest.rejectUnknown(allowing: "path", "paths")
        let paths = try FilePaths.listedFollowed(in: rest, inside: root)
        text = FilePaths.listing(paths.map { isRelative ? FilePaths.relative($0, to: root) ?? $0 : $0 })
    }
}

public struct FilesRenameRequest: Equatable, Sendable {
    public let path: String
    public let name: String

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "name")
        path = try FilePaths.below(arguments["path"], root: root)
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
        path = try FilePaths.followed(ifGiven: arguments["path"], inside: root) ?? root
    }
}

public struct FilesShowInFinderRequest: Equatable, Sendable {
    /// Empty shows the folder of the space rather than selecting it in its parent.
    public let paths: [String]

    public init(arguments: [String: String], root: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "paths")
        guard arguments["path"] != nil || arguments["paths"] != nil else {
            paths = []
            return
        }
        paths = try FilePaths.listedFollowed(in: arguments, inside: root)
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

private extension FilePaths {
    static func below(_ path: String?, root: String) throws(CommandError) -> String {
        let path = try existing(path, inside: root)
        guard path != resolve(root, inside: root) else { throw .invalidArguments("path cannot be the folder of the space") }
        return path
    }

    static func followed(ifGiven path: String?, inside root: String) throws(CommandError) -> String? {
        guard let path else { return nil }
        return try followed(path, inside: root)
    }

    static func listedFollowed(in arguments: [String: String], inside root: String) throws(CommandError) -> [String] {
        try listed(in: arguments) { path throws(CommandError) in try followed(path, inside: root) }
    }

    static func listedBelow(in arguments: [String: String], root: String) throws(CommandError) -> [String] {
        try listed(in: arguments) { path throws(CommandError) in try below(path, root: root) }
    }
}
