public enum FilePaths {
    /// The absolute path with `.` and `..` resolved, or nil when it is relative or lies outside `root`. The root itself lies inside.
    public static func resolve(_ path: String, inside root: String) -> String? {
        guard let resolved = lexical(path), let root = lexical(root) else { return nil }
        let isInside = resolved == root || root == "/" || resolved.hasPrefix(root + "/")
        return isInside ? resolved : nil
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
