import Foundation

public enum Folder {
    public static func target(in arguments: [String: String], home: String) throws(CommandError) -> String {
        try arguments.rejectUnknown(allowing: "path")
        guard let path = arguments["path"] else { throw .invalidArguments("path is required") }
        return try canonical(path, home: home)
    }

    public static func canonical(_ path: String, home: String) throws(CommandError) -> String {
        let folder = try existing(path, home: home, argument: "path")
        guard let real = realPath(folder) else { throw .invalidArguments("path is not an existing folder") }
        return real
    }

    public static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    static func existing(_ path: String, home: String, argument: String) throws(CommandError) -> String {
        let expanded = try absolute(path, home: home, argument: argument)
        guard exists(expanded) else { throw .invalidArguments("\(argument) is not an existing folder") }
        return expanded
    }

    static func absolute(_ path: String, home: String, argument: String) throws(CommandError) -> String {
        let expanded = path == "~" ? home : path.hasPrefix("~/") ? home + path.dropFirst() : path
        guard expanded.hasPrefix("/") else { throw .invalidArguments("\(argument) must be an absolute path") }
        return expanded
    }

    /// Reads only up to the first other name, so a large folder costs no more than an empty one.
    public static func holdsNothing(_ path: String, besides skipped: Set<String>) -> Bool {
        guard let folder = opendir(path) else { return false }
        defer { closedir(folder) }
        while let entry = readdir(folder) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { String(bytes: $0.prefix(Int(entry.pointee.d_namlen)), encoding: .utf8) }
            guard let name, [".", ".."].contains(name) || skipped.contains(name) else { return false }
        }
        return true
    }

    public static func exists(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
    }
}
