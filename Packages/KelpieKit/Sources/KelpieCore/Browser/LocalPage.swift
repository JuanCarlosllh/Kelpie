import Foundation

/// The only file URL a browser tab may load: a file inside the folder of its space, with read access to that folder alone.
public struct LocalPage: Equatable, Sendable {
    public let url: URL
    public let folder: String

    public init?(url: URL, folder: String) {
        guard url.isFileURL, url.host()?.isEmpty != false, FilePaths.resolve(url.path(percentEncoded: false), inside: folder) != nil else { return nil }
        self.url = url
        self.folder = folder
    }

    public init?(file path: String, in folder: String) {
        self.init(url: URL(filePath: path), folder: folder)
    }
}
