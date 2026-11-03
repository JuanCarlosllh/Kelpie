import Foundation

/// What a click on a link in the reader does. No link launches an app: a binary goes to the editor, which refuses it.
public enum MarkdownLink: Equatable, Sendable {
    case web(URL)
    case top
    case heading(String)
    case markdown(String, heading: String?)
    case file(String)
    case nothing

    public static func isMarkdown(_ path: String) -> Bool {
        ["md", "markdown"].contains((path as NSString).pathExtension.lowercased())
    }

    /// Without its `#`, decoded and lowercased, as the reader's anchors are.
    public static func anchor(_ fragment: String?) -> String? {
        guard var text = fragment else { return nil }
        if text.hasPrefix("#") { text.removeFirst() }
        let anchor = (text.removingPercentEncoding ?? text).lowercased()
        return anchor.isEmpty ? nil : anchor
    }

    /// `url` is already resolved against the document. A path written from the root of a repository is missing on disk,
    /// so it is looked for under `root`, the folder of the space.
    public static func action(for url: URL, in document: String, root: String?) -> MarkdownLink {
        switch url.scheme?.lowercased() {
        case "http", "https": return .web(url)
        case "file": break
        default: return .nothing
        }
        let anchor = anchor(url.fragment(percentEncoded: true)).flatMap { $0 == "top" ? nil : $0 }
        // standardizingPath would drop /private from an existing path, so it would no longer match the real path of the document
        var path = url.path(percentEncoded: false)
        if path.count > 1, path.hasSuffix("/") { path.removeLast() }
        if path == document { return anchor.map(MarkdownLink.heading) ?? .top }
        let files = FileManager.default
        if let root, !files.fileExists(atPath: path), files.fileExists(atPath: root + path) { path = root + path }
        if Folder.exists(path) { return .nothing }
        return isMarkdown(path) ? .markdown(path, heading: anchor) : .file(path)
    }
}
