import Foundation
import KelpieCore

/// Imports the colour themes of a GitHub repository, from its own files or, when it builds them at release, from Open VSX.
public struct ThemeDownloads: ThemeImporting {
    static let manifestCap = 1 << 20
    static let themeCap = 4 << 20
    static let packageCap = 50 << 20
    static let fetchesPerTheme = 10

    private let transport: any ThemeFetching

    public init() {
        transport = ThemeTransport()
    }

    init(transport: any ThemeFetching) {
        self.transport = transport
    }

    public func download(_ url: String) async throws(CommandError) -> ThemeDownload {
        let source = try ThemeSource.parse(url)
        guard let data = try await fetch(source.raw("package.json"), cap: Self.manifestCap) else {
            throw .invalidArguments("there is no package.json at \(source.place)")
        }
        var manifest = try ThemeManifest.parse(data, in: source.place, publisher: source.owner, name: source.repository)
        if manifest.isLocalised { manifest = try await manifest.labelled(by: fetch(source.raw("package.nls.json"), cap: Self.manifestCap)) }
        let files = try await Self.collect(manifest.themes) { path throws(CommandError) in
            try await fetch(source.raw(path), cap: Self.themeCap)
        }
        if let files { return Self.download(manifest, url: source.url, origin: "repository", files: files) }
        return try await openVSX(manifest, url: source.url)
    }

    /// Reads each theme with the files fetched so far and fetches the one it misses, includes too. Nil when the source lacks one.
    static func collect(
        _ themes: [ThemeDownload.Theme], fetch: (String) async throws(CommandError) -> Data?,
    ) async throws(CommandError) -> [String: Data]? {
        var files: [String: Data] = [:]
        for theme in themes.prefix(ThemeFolder.maxThemes) {
            for _ in 0 ..< fetchesPerTheme {
                do {
                    _ = try VSCodeTheme.read(theme.path, uiTheme: theme.uiTheme) { path in
                        guard let data = files[path] else { throw CocoaError(.fileNoSuchFile) }
                        return data
                    }
                    break
                } catch let .unreadable(path) where files[path] == nil {
                    guard let data = try await fetch(path) else { return nil }
                    files[path] = data
                } catch {
                    break
                }
            }
        }
        return files
    }

    private func openVSX(_ manifest: ThemeManifest, url: String) async throws(CommandError) -> ThemeDownload {
        let missing = "a listed theme file is not in the repository, and \(manifest.publisher).\(manifest.name) is not on Open VSX"
        guard ThemeSource.isName(manifest.publisher), ThemeSource.isName(manifest.name) else { throw .invalidArguments(missing) }
        let api = ThemeTransport.openVSX.appending(path: manifest.publisher).appending(path: manifest.name).appending(path: "latest")
        guard let reply = try await fetch(api, cap: Self.manifestCap),
              let info = try? JSONSerialization.jsonObject(with: reply) as? [String: Any],
              let version = info["version"] as? String,
              let link = ((info["files"] as? [String: Any])?["download"] as? String).flatMap(URL.init(string:)),
              let package = try await fetch(link, cap: Self.packageCap) else { throw .invalidArguments(missing) }
        let entries = try PackageEntries(package)
        guard let data = try entries.data("package.json", cap: Self.manifestCap) else {
            throw .invalidArguments("\(manifest.publisher).\(manifest.name) \(version) on Open VSX has no package.json")
        }
        var packaged = try ThemeManifest.parse(data, in: "Open VSX", publisher: manifest.publisher, name: manifest.name)
        if packaged.isLocalised {
            packaged = try packaged.labelled(by: entries.data("package.nls.json", cap: Self.manifestCap))
        }
        guard let files = try await Self.collect(packaged.themes, fetch: { path throws(CommandError) in
            try entries.data(path, cap: Self.themeCap)
        }) else {
            throw .invalidArguments("\(packaged.extensionID) \(version) on Open VSX lacks a theme file it lists")
        }
        return Self.download(packaged, url: url, origin: "Open VSX \(version)", files: files)
    }

    private func fetch(_ url: URL, cap: Int) async throws(CommandError) -> Data? {
        try await Self.capped(transport.fetch(url), cap: cap, name: url.lastPathComponent)
    }

    private static func capped(_ data: Data?, cap: Int, name: String) throws(CommandError) -> Data? {
        guard let data, data.count > cap else { return data }
        throw .invalidArguments("\(name) is larger than \(cap >> 20) MiB")
    }

    private static func download(_ manifest: ThemeManifest, url: String, origin: String, files: [String: Data]) -> ThemeDownload {
        ThemeDownload(extensionID: manifest.extensionID, title: manifest.title, url: url, origin: origin, themes: manifest.themes, files: files)
    }
}
