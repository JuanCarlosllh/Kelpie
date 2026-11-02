import Foundation
import KelpieCore

struct FileFilterState: Equatable {
    var query = ""
    /// Nil while the query is blank, so the section shows the tree.
    var results: FileTree?
    var total = 0
    var isListing = false
    var isComplete = true
}

private struct ListingKey: Equatable {
    let root: String
    let includesIgnored: Bool
}

@MainActor
final class FileFilterTasks {
    static let matchLimit = 1000

    let folders: any FolderReading
    private let model: WorkspaceModel
    private var listing: (key: ListingKey, files: FileListing)?
    private var generation = 0

    init(model: WorkspaceModel, folders: any FolderReading) {
        self.model = model
        self.folders = folders
    }

    /// Typing more reuses the listing. A new search, a refresh, another root or a change of Show Ignored Files reads it again.
    @discardableResult
    func filter(_ query: String, root: String?, visibility: FileVisibility, rereading: Bool = false) -> Task<Void, Never> {
        generation += 1
        let ticket = generation
        let text = query.trimmingCharacters(in: .whitespaces)
        let wasBlank = model.fileFilter.query.trimmingCharacters(in: .whitespaces).isEmpty
        guard let root, !text.isEmpty else {
            model.fileFilter = FileFilterState(query: query)
            return Task {}
        }
        let key = ListingKey(root: root, includesIgnored: visibility.showsIgnored)
        let cached = listing.flatMap { $0.key == key ? $0.files : nil }
        let reused = rereading || wasBlank ? nil : cached
        model.fileFilter.query = query
        model.fileFilter.isListing = reused == nil
        if model.fileFilter.results?.root != root {
            model.fileFilter.results = nil
        }
        return Task {
            let files: FileListing
            if let reused {
                files = reused
            } else {
                files = await folders.files(under: root, includingIgnored: visibility.showsIgnored)
                guard ticket == generation else { return }
                listing = (key, files)
            }
            let limit = Self.matchLimit
            let matches = await Task.detached { FileMatches.find(text, in: files.files, visibility: visibility, limit: limit) }.value
            guard ticket == generation else { return }
            let shown = matches.files.filter { !Folder.exists("\(root)/\($0.path)") }
            model.fileFilter = FileFilterState(
                query: query,
                results: FileTree(root: root, matches: shown, visibility: visibility),
                total: matches.total,
                isComplete: files.isComplete,
            )
        }
    }
}
