/// Receives what the Files section shows whenever a file list setting changes.
@MainActor
public protocol FileListConfiguring: AnyObject {
    func apply(_ visibility: FileVisibility)
}
