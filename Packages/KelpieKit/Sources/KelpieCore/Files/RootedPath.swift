import Foundation

/// Resolves `.` and `..` by their text and follows no link, so a path the Files section shows always stays inside its root.
public enum RootedPath {
    public static func existing(_ path: String?, in root: String) throws(CommandError) -> String {
        guard let path else { throw .invalidArguments("path is required") }
        guard path.hasPrefix("/") else { throw .invalidArguments("path must be an absolute path") }
        guard let resolved = resolve(path, in: root) else { throw .invalidArguments("path is outside the folder of the space") }
        guard FileManager.default.fileExists(atPath: resolved) else { throw .invalidArguments("path does not exist") }
        return resolved
    }

    public static func resolve(_ path: String, in root: String) -> String? {
        guard let path = standardized(path), let root = standardized(root) else { return nil }
        let inside = root == "/" || path == root || path.hasPrefix(root + "/")
        return inside ? path : nil
    }

    public static func relative(_ path: String, to root: String) -> String? {
        guard let path = resolve(path, in: root), let root = standardized(root) else { return nil }
        return path == root ? "." : String(path.dropFirst(root == "/" ? 1 : root.count + 1))
    }

    private static func standardized(_ path: String) -> String? {
        guard path.hasPrefix("/") else { return nil }
        var parts: [Substring] = []
        for part in path.split(separator: "/") where part != "." {
            if part == ".." {
                guard !parts.isEmpty else { return nil }
                parts.removeLast()
            } else {
                parts.append(part)
            }
        }
        return "/" + parts.joined(separator: "/")
    }
}
