import Foundation

/// Decides where dragged entries land before anything touches the disk. Name clashes are left to the disk.
public enum FileDrop: Equatable, Sendable {
    case move(into: String)
    case alreadyThere
    case intoItself

    /// A folder row receives the drop, a file row gives the folder that holds it, and no row gives the folder of the space.
    public init(dragging paths: [String], onto row: FolderEntry?, root: String) {
        let folder = switch row {
        case nil: root
        case let row? where row.isFolder: row.path
        case let row?: (row.path as NSString).deletingLastPathComponent
        }
        self.init(moving: paths, into: folder)
    }

    public init(moving paths: [String], into folder: String) {
        let paths = FilePaths.outermost(paths)
        if paths.contains(where: { folder == $0 || folder.hasPrefix($0 + "/") }) {
            self = .intoItself
        } else if Self.leaving(paths, for: folder).isEmpty {
            self = .alreadyThere
        } else {
            self = .move(into: folder)
        }
    }

    /// As in Finder, entries that already sit in the folder stay where they are.
    public static func leaving(_ paths: [String], for folder: String) -> [String] {
        paths.filter { !sits($0, in: folder) }
    }

    public static func sits(_ path: String, in folder: String) -> Bool {
        (path as NSString).deletingLastPathComponent == folder
    }
}
