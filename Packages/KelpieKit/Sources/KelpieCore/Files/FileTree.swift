import Foundation

/// The folders that the Files section shows. A folder is read when it opens and forgotten when it closes, so no listing goes stale out of sight.
public struct FileTree: Equatable, Sendable {
    public private(set) var root: String?
    private var expanded: Set<String> = []
    private var children: [String: [FolderEntry]] = [:]

    public init(root: String? = nil) {
        self.root = root
    }

    public mutating func show(root: String?) {
        guard root != self.root else { return }
        self = FileTree(root: root)
    }

    /// A listing that arrives after its folder closed is dropped.
    public mutating func load(_ entries: [FolderEntry], in folder: String) {
        guard folder == root || expanded.contains(folder) else { return }
        children[folder] = entries.sorted { first, second in
            guard first.isFolder == second.isFolder else { return first.isFolder }
            return first.name.localizedStandardCompare(second.name) == .orderedAscending
        }
    }

    public func children(of folder: String) -> [FolderEntry]? {
        children[folder]
    }

    public func isExpanded(_ folder: String) -> Bool {
        expanded.contains(folder)
    }

    /// Returns whether the folder still has to be read.
    public mutating func expand(_ folder: String) -> Bool {
        expanded.insert(folder)
        return children[folder] == nil
    }

    public mutating func collapse(_ folder: String) {
        let inside = { (path: String) in path == folder || path.hasPrefix(folder + "/") }
        expanded = expanded.filter { !inside($0) }
        children = children.filter { !inside($0.key) }
    }

    /// The shown folders whose listing a change can alter: the folder that holds each path, and the path when it is a shown folder.
    public func folders(touchedBy paths: [String]) -> Set<String> {
        paths.reduce(into: []) { touched, path in
            for folder in [(path as NSString).deletingLastPathComponent, path] where children[folder] != nil {
                touched.insert(folder)
            }
        }
    }
}
