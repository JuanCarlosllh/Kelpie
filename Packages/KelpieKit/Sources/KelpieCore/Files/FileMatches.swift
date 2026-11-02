import Foundation

/// The files a filter query finds, at most a limit of them in path order, with how many matched in all.
public struct FileMatches: Equatable, Sendable {
    public let files: [ListedFile]
    public let total: Int

    public init(files: [ListedFile], total: Int) {
        self.files = files
        self.total = total
    }

    /// A query matches the file name, or the relative path when it holds a slash, ignoring case and accents.
    public static func find(_ query: String, in listing: [ListedFile], visibility: FileVisibility, limit: Int) -> FileMatches {
        let key = query.contains("/") ? \ListedFile.path : \ListedFile.name
        let found = listing.filter { file in
            visibility.shows(file) && file[keyPath: key].range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        return FileMatches(files: Array(found.sorted { $0.path < $1.path }.prefix(limit)), total: found.count)
    }
}
