import Foundation

/// What Checkout holds: the chosen folders and the base's folders read so far for suggestions.
struct SparseChoice: Equatable, Sendable {
    var isSelected = false
    var folders: [String] = []
    var typed = ""
    var listedBase: String?
    var listed: [String: [String]] = [:]
}

public extension WorktreeForm {
    enum Checkout: CaseIterable, Sendable {
        case full
        case selectedFolders
    }

    /// The folders right below `parent` in the tree of `base`, which the sheet reads from git.
    struct FolderListing: Hashable, Sendable {
        public let base: String
        public let parent: String

        public init(base: String, parent: String) {
            self.base = base
            self.parent = parent
        }
    }

    var checkout: Checkout {
        sparse.isSelected ? .selectedFolders : .full
    }

    var folders: [String] {
        sparse.folders
    }

    /// The next listing the suggestions need, or nil once it is read.
    var folderListing: FolderListing? {
        guard sparse.isSelected, let base = folderBase else { return nil }
        let parent = Self.parent(of: sparse.typed)
        guard sparse.listedBase != base || sparse.listed[parent] == nil else { return nil }
        return FolderListing(base: base, parent: parent)
    }

    mutating func selectCheckout(_ checkout: Checkout) {
        sparse.isSelected = checkout == .selectedFolders
        failure = nil
    }

    mutating func editFolders(_ tokens: [String]) {
        var folders: [String] = []
        for token in tokens {
            let folder = Self.folder(token)
            if !folder.isEmpty, !folders.contains(folder) { folders.append(folder) }
        }
        sparse.folders = folders
        failure = nil
    }

    /// The path the user is typing in a new token, whose folder is listed next.
    mutating func typeFolder(_ text: String) {
        sparse.typed = text
    }

    /// Folders of a base the user has since left are dropped.
    mutating func load(folders: [String], for listing: FolderListing) {
        guard listing.base == folderBase else { return }
        if sparse.listedBase != listing.base {
            sparse.listedBase = listing.base
            sparse.listed = [:]
        }
        sparse.listed[listing.parent] = folders
    }

    /// The listed folders below the typed path, those whose name starts with its last part first.
    func folderSuggestions(for typed: String) -> [String] {
        guard sparse.listedBase == folderBase, let listed = sparse.listed[Self.parent(of: typed)] else { return [] }
        let start = Self.trimmedStart(typed)
        let leaf = start.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init)?.lowercased() ?? ""
        let names = listed.filter { !sparse.folders.contains($0) }.map { ($0, Self.leaf(of: $0).lowercased()) }
        guard !leaf.isEmpty else { return names.map(\.0) }
        return names.filter { $0.1.hasPrefix(leaf) }.map(\.0) + names.filter { !$0.1.hasPrefix(leaf) && $0.1.contains(leaf) }.map(\.0)
    }
}

extension WorktreeForm {
    /// Full Checkout keeps the folders, so switching back to Only Selected Folders restores them.
    var sparseArgument: String? {
        sparse.isSelected ? sparse.folders.joined(separator: "\n") : nil
    }

    var hasCheckoutToCreate: Bool {
        !sparse.isSelected || !sparse.folders.isEmpty
    }

    /// Branch opens the picked branch, so its folders come from that branch instead of Start from.
    var folderBase: String? {
        if segment == .branch { return existingBranch?.name }
        let shown = base.trimmingCharacters(in: .whitespacesAndNewlines)
        return shown.isEmpty ? defaultBase : shown
    }

    static func folder(_ typed: String) -> String {
        typed.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private static func trimmedStart(_ typed: String) -> String {
        String(typed.trimmingCharacters(in: .whitespaces).drop { $0 == "/" })
    }

    private static func parent(of typed: String) -> String {
        let start = trimmedStart(typed)
        guard let slash = start.lastIndex(of: "/") else { return "" }
        return folder(String(start[..<slash]))
    }

    private static func leaf(of folder: String) -> String {
        folder.split(separator: "/").last.map(String.init) ?? folder
    }
}
