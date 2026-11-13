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

    static func entryExists(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)) != nil
    }

    static func relative(_ path: String, to root: String) -> String? {
        guard let path = resolve(path, inside: root), let root = resolve(root, inside: root) else { return nil }
        return path == root ? "." : String(path.dropFirst(root == "/" ? 1 : root.count + 1))
    }
}
