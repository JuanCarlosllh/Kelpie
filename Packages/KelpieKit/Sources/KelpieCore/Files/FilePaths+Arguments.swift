import Foundation

public extension FilePaths {
    static func existing(_ path: String?, inside root: String) throws(CommandError) -> String {
        guard let path else { throw .invalidArguments("path is required") }
        guard path.hasPrefix("/") else { throw .invalidArguments("path must be an absolute path") }
        guard let resolved = resolve(path, inside: root) else { throw .invalidArguments("path is outside the folder of the space") }
        guard FileManager.default.fileExists(atPath: resolved) else { throw .invalidArguments("path does not exist") }
        return resolved
    }

    static func relative(_ path: String, to root: String) -> String? {
        guard let path = resolve(path, inside: root), let root = resolve(root, inside: root) else { return nil }
        return path == root ? "." : String(path.dropFirst(root == "/" ? 1 : root.count + 1))
    }
}
