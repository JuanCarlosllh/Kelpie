import Foundation

public extension FilePaths {
    /// The entry itself, so a link counts even when its target is gone.
    static func existing(_ path: String?, inside root: String) throws(CommandError) -> String {
        guard let path else { throw .invalidArguments("path is required") }
        guard path.hasPrefix("/") else { throw .invalidArguments("path must be an absolute path") }
        guard let resolved = resolve(path, inside: root) else { throw .invalidArguments("path is outside the folder of the space") }
        guard entryExists(resolved) else { throw .invalidArguments("path does not exist") }
        return resolved
    }

    /// For a command that reads or opens the entry, so a link cannot lead it out of the folder.
    static func followed(_ path: String?, inside root: String) throws(CommandError) -> String {
        let path = try existing(path, inside: root)
        guard let target = Folder.realPath(path) else { throw .invalidArguments("path is a broken link") }
        guard let realRoot = Folder.realPath(root), resolve(target, inside: realRoot) != nil else {
            throw .invalidArguments("path leads outside the folder of the space")
        }
        return path
    }

    /// File names hold commas but almost never line breaks, so `paths` carries one absolute path per line. A single `path` still works.
    static func listed(
        in arguments: [String: String], checking check: (String) throws(CommandError) -> String,
    ) throws(CommandError) -> [String] {
        switch (arguments["path"], arguments["paths"]) {
        case (_?, _?): throw .invalidArguments("pass path or paths, not both")
        case let (path?, nil): return try [check(path)]
        case let (nil, paths?):
            let lines = paths.split(whereSeparator: \.isNewline).map(String.init)
            guard !lines.isEmpty else { throw .invalidArguments("paths holds no path") }
            guard lines.allSatisfy({ $0.hasPrefix("/") }) else { throw .invalidArguments("paths must hold one absolute path per line") }
            return try lines.map { line throws(CommandError) in try check(line) }
        case (nil, nil): throw .invalidArguments("paths is required")
        }
    }

    static func entryExists(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)) != nil
    }

    static func relative(_ path: String, to root: String) -> String? {
        guard let path = resolve(path, inside: root), let root = resolve(root, inside: root) else { return nil }
        return path == root ? "." : String(path.dropFirst(root == "/" ? 1 : root.count + 1))
    }
}
