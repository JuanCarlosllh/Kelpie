public enum FilePaths {
    /// The absolute path with `.` and `..` resolved, or nil when it is relative or lies outside `root`. The root itself lies inside.
    public static func resolve(_ path: String, inside root: String) -> String? {
        guard let resolved = lexical(path), let root = lexical(root) else { return nil }
        let isInside = resolved == root || root == "/" || resolved.hasPrefix(root + "/")
        return isInside ? resolved : nil
    }

    /// A path inside another listed folder goes along with that folder, so acting on both would fail part way.
    public static func outermost(_ paths: [String]) -> [String] {
        var kept: [String] = []
        for path in paths where !paths.contains(where: { path.hasPrefix($0 + "/") }) && !kept.contains(path) {
            kept.append(path)
        }
        return kept
    }

    private static func lexical(_ path: String) -> String? {
        guard path.hasPrefix("/") else { return nil }
        var parts: [Substring] = []
        for part in path.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": _ = parts.popLast()
            default: parts.append(part)
            }
        }
        return "/" + parts.joined(separator: "/")
    }
}
