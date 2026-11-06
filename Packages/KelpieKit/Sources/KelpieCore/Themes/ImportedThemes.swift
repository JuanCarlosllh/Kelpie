import Foundation

/// What an import fetched: the manifest's facts and every file its themes read, by path inside the extension.
public struct ThemeDownload: Sendable {
    public struct Theme: Equatable, Sendable {
        public let label: String
        public let uiTheme: String?
        public let path: String

        public init(label: String, uiTheme: String?, path: String) {
            self.label = label
            self.uiTheme = uiTheme
            self.path = path
        }
    }

    /// `publisher.name` in lowercase, which also names the folder.
    public let extensionID: String
    public let title: String
    public let url: String
    /// Where the files came from, such as `repository` or `Open VSX 3.19.0`.
    public let origin: String
    public let themes: [Theme]
    public let files: [String: Data]

    public init(extensionID: String, title: String, url: String, origin: String, themes: [Theme], files: [String: Data]) {
        self.extensionID = extensionID
        self.title = title
        self.url = url
        self.origin = origin
        self.themes = themes
        self.files = files
    }
}

/// An extension in the themes folder, as its `source.json` keeps it.
public struct ImportedExtension: Codable, Equatable, Sendable {
    public struct Theme: Codable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let uiTheme: String?
        public let path: String
        public let isDark: Bool
        public let hasTerminal: Bool

        public init(id: String, title: String, uiTheme: String?, path: String, isDark: Bool, hasTerminal: Bool) {
            self.id = id
            self.title = title
            self.uiTheme = uiTheme
            self.path = path
            self.isDark = isDark
            self.hasTerminal = hasTerminal
        }
    }

    public let extensionID: String
    public let title: String
    public let url: String
    public let origin: String
    public let themes: [Theme]

    public init(extensionID: String, title: String, url: String, origin: String, themes: [Theme]) {
        self.extensionID = extensionID
        self.title = title
        self.url = url
        self.origin = origin
        self.themes = themes
    }
}

/// The ids an import added, and each theme it left out with the reason.
public struct ThemeImport: Codable, Equatable, Sendable {
    public let extensionID: String
    public let added: [String]
    public let skipped: [String: String]

    public init(extensionID: String, added: [String], skipped: [String: String]) {
        self.extensionID = extensionID
        self.added = added
        self.skipped = skipped
    }
}

public protocol ThemeStoring: ThemeLoading {
    func extensions() -> [ImportedExtension]
    func save(_ download: ThemeDownload) throws(CommandError) -> ThemeImport
    func remove(extension id: String) throws(CommandError)
}

public extension ThemeCatalog {
    init(extensions: [ImportedExtension]) {
        self.init(imported: extensions.flatMap { imported in
            imported.themes.map { ThemeEntry(id: $0.id, title: $0.title, isDark: $0.isDark, hasTerminal: $0.hasTerminal) }
        })
    }
}

public protocol ThemeImporting: Sendable {
    func download(_ url: String) async throws(CommandError) -> ThemeDownload
}
