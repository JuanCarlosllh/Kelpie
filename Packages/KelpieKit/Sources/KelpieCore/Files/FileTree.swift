import Foundation

/// The folders that the Files section shows. A folder is read when it opens and forgotten when it closes, so no listing goes stale out of sight.
public struct FileTree: Equatable, Sendable {
    public private(set) var root: String?
    public private(set) var visibility: FileVisibility
    /// Filter results: every folder is open and the user's clicks do not read or forget folders.
    public private(set) var isFixed = false
    private var expanded: Set<String> = []
    private var listings: [String: [FolderEntry]] = [:]
    /// The listings as the visibility leaves them, kept apart because the outline asks for each row by index.
    private var children: [String: [FolderEntry]] = [:]

    public init(root: String? = nil, visibility: FileVisibility = FileVisibility()) {
        self.root = root
        self.visibility = visibility
    }

    /// Filter results, with each folder ignored only when every match inside it is.
    public init(root: String, matches: [ListedFile], visibility: FileVisibility) {
        self.init(root: root, visibility: visibility)
        isFixed = true
        var folders: [String: [String: FolderEntry]] = [:]
        for file in matches {
            let parts = file.path.split(separator: "/").map(String.init)
            var folder = root
            for (index, name) in parts.enumerated() {
                let path = "\(folder)/\(name)"
                let isFile = index == parts.count - 1
                let isIgnored = file.isIgnored && (folders[folder]?[path]?.isIgnored ?? true)
                folders[folder, default: [:]][path] = FolderEntry(name: name, path: path, isFolder: !isFile, isIgnored: isIgnored)
                if !isFile { expanded.insert(path) }
                folder = path
            }
        }
        for (folder, entries) in folders {
            load(Array(entries.values), in: folder)
        }
    }

    public mutating func show(root: String?) {
        guard root != self.root else { return }
        self = FileTree(root: root, visibility: visibility)
    }

    /// A folder out of sight would keep a listing that goes stale, so one that the new visibility hides closes.
    public mutating func show(_ visibility: FileVisibility) {
        self.visibility = visibility
        children = listings.mapValues { $0.filter(visibility.shows) }
        for folder in expanded.sorted() where expanded.contains(folder) && isHidden(folder) {
            collapse(folder)
        }
    }

    /// The folders a refresh reads again.
    public var loadedFolders: [String] {
        guard let root else { return [] }
        return [root] + expanded.sorted()
    }

    /// A listing that arrives after its folder closed is dropped, and an open folder it no longer holds is forgotten.
    public mutating func load(_ entries: [FolderEntry], in folder: String) {
        guard folder == root || expanded.contains(folder) else { return }
        let folders = Set(entries.filter(\.isFolder).map(\.path))
        for lost in expanded.filter({ ($0 as NSString).deletingLastPathComponent == folder && !folders.contains($0) }) {
            collapse(lost)
        }
        let listing = entries.sorted { first, second in
            guard first.isFolder == second.isFolder else { return first.isFolder }
            return first.name.localizedStandardCompare(second.name) == .orderedAscending
        }
        listings[folder] = listing
        children[folder] = listing.filter(visibility.shows)
    }

    public func children(of folder: String) -> [FolderEntry]? {
        children[folder]
    }

    /// What the outline shows, relative to the root and in its order, with a slash after each folder.
    public func rows(limit: Int) -> [String] {
        guard let root else { return [] }
        var rows: [String] = []
        var pending = Array((children(of: root) ?? []).reversed())
        while let entry = pending.popLast(), rows.count < limit {
            rows.append(Self.row(of: entry, below: root))
            if entry.isFolder, isExpanded(entry.path) {
                pending += (children(of: entry.path) ?? []).reversed()
            }
        }
        return rows
    }

    public func rows(of entries: [FolderEntry]) -> [String] {
        guard let root else { return [] }
        return entries.map { Self.row(of: $0, below: root) }
    }

    private static func row(of entry: FolderEntry, below root: String) -> String {
        String(entry.path.dropFirst(root.count + 1)) + (entry.isFolder ? "/" : "")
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
        listings = listings.filter { !inside($0.key) }
        children = children.filter { !inside($0.key) }
    }

    private func isHidden(_ folder: String) -> Bool {
        let parent = (folder as NSString).deletingLastPathComponent
        guard let entry = listings[parent]?.first(where: { $0.path == folder }) else { return false }
        return !visibility.shows(entry)
    }

    /// The shown folders whose listing a change can alter: the folder that holds each path, and the path when it is a shown folder.
    public func folders(touchedBy paths: [String]) -> Set<String> {
        paths.reduce(into: []) { touched, path in
            for folder in [(path as NSString).deletingLastPathComponent, path] where listings[folder] != nil {
                touched.insert(folder)
            }
        }
    }
}
