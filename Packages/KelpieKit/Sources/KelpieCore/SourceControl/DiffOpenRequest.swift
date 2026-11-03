import Foundation

/// Where `diff.open` lands: the space, its review, and the file to scroll to.
public struct DiffDestination: Equatable, Sendable {
    public let space: Space
    public let target: DiffTarget
    public let file: String?
}

public struct DiffOpenRequest: Equatable, Sendable {
    /// Absolute and real up to its deepest existing folder, so a deleted file resolves like its siblings.
    public let path: String
    public let scope: DiffScope
    public let isPreview: Bool

    public init(arguments: [String: String], home: String) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "path", "scope", "commit", "preview")
        guard let raw = arguments["path"] else { throw .invalidArguments("path is required") }
        let absolute = try Folder.absolute(raw, home: home, argument: "path")
        path = Self.real((absolute as NSString).standardizingPath)
        scope = try Self.scope(arguments["scope"], commit: arguments["commit"])
        switch arguments["preview"] {
        case nil, "true": isPreview = true
        case "false": isPreview = false
        default: throw .invalidArguments("preview must be true or false")
        }
    }

    /// The worktree that holds the path, or the checkout of the project that does, and the file to scroll to. The root itself names no file.
    public func target(in workspace: Workspace) throws(CommandError) -> DiffDestination {
        let space = workspace.space(containing: path)
        guard let root = workspace.reviewRoot(of: space), path == root || path.hasPrefix(root + "/") else {
            throw .invalidArguments("path is not in a project")
        }
        return DiffDestination(space: space, target: DiffTarget(root: root, scope: scope), file: path == root ? nil : String(path.dropFirst(root.count + 1)))
    }

    /// Only a hash reaches git as a revision, so a socket value cannot become an option.
    private static func scope(_ name: String?, commit: String?) throws(CommandError) -> DiffScope {
        guard let name else { throw .invalidArguments("scope is required") }
        guard ["uncommitted", "branch", "commit"].contains(name) else { throw .invalidArguments("scope must be uncommitted, branch or commit") }
        guard name == "commit" else {
            guard commit == nil else { throw .invalidArguments("commit is only for scope=commit") }
            return name == "branch" ? .branch : .uncommitted
        }
        guard let commit else { throw .invalidArguments("commit is required for scope=commit") }
        guard (7 ... 64).contains(commit.count), commit.allSatisfy(\.isHexDigit) else { throw .invalidArguments("commit must be a commit hash") }
        return .commit(commit.lowercased())
    }

    private static func real(_ path: String) -> String {
        var head = path
        var tail: [String] = []
        while head != "/", Folder.realPath(head) == nil {
            tail.insert((head as NSString).lastPathComponent, at: 0)
            head = (head as NSString).deletingLastPathComponent
        }
        return tail.reduce(Folder.realPath(head) ?? head) { ($0 as NSString).appendingPathComponent($1) }
    }
}
