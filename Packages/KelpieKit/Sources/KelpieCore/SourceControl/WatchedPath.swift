/// Sorts a file event under a worktree or its own git folder.
public enum WatchedPath {
    public enum Kind: Equatable, Sendable {
        /// The working files changed: rerun status and the diffs.
        case files
        /// HEAD, a ref, the index or an operation changed: also rerun the log.
        case git
        case ignored
    }

    /// Kelpie's own reads use a private index, so a write to the real one always comes from someone else. Objects only follow a ref change.
    public static func kind(of path: String, root: String, gitDir: String) -> Kind {
        if let inside = relative(path, to: gitDir) {
            return inside.hasPrefix("objects/") || inside.hasSuffix(".lock") ? .ignored : .git
        }
        return relative(path, to: root) == nil ? .ignored : .files
    }

    private static func relative(_ path: String, to folder: String) -> String? {
        if path == folder { return "" }
        guard path.hasPrefix(folder + "/") else { return nil }
        return String(path.dropFirst(folder.count + 1))
    }
}
