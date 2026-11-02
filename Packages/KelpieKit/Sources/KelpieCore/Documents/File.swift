import Foundation

public enum File {
    /// A regular file, so a folder at the path does not count.
    public static func exists(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && !isFolder.boolValue
    }

    public static func canonical(_ path: String, home: String) throws(CommandError) -> String {
        let absolute = try Folder.absolute(path, home: home, argument: "path")
        guard let real = Folder.realPath(absolute), exists(real) else { throw .invalidArguments("path is not an existing file") }
        return real
    }
}
