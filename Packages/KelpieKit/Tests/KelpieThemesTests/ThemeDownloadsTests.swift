import Darwin
import Foundation
import KelpieCore
@testable import KelpieThemes
import Testing

/// Serves recorded files by URL, as GitHub and Open VSX would, and records what was asked.
private final class RecordedHosts: ThemeFetching, @unchecked Sendable {
    private let lock = NSLock()
    private let replies: [String: Data]
    private var asked: [String] = []

    init(_ replies: [String: Data]) {
        self.replies = replies
    }

    var requests: [String] {
        lock.withLock { asked }
    }

    func fetch(_ url: URL) async throws(CommandError) -> Data? {
        lock.withLock { asked.append(url.absoluteString) }
        return replies[url.absoluteString]
    }
}

struct ThemeDownloadsTests {
    private static let raw = "https://raw.githubusercontent.com/catppuccin/vscode/HEAD/"
    private static let manifest = Data(#"""
    {"name": "catppuccin-vsc", "displayName": "Catppuccin", "publisher": "Catppuccin",
     "contributes": {"themes": [{"label": "Catppuccin Mocha", "uiTheme": "vs-dark", "path": "./themes/mocha.json"}]}}
    """#.utf8)
    private static let mocha = Data(##"{"type": "dark", "include": "./base.json", "colors": {"editor.background": "#1e1e2e"}}"##.utf8)
    private static let base = Data(##"{"colors": {"editor.foreground": "#cdd6f4"}}"##.utf8)

    /// A real `.vsix`, zipped by the system zip, with its files under `extension/`.
    private static func package(_ files: [String: Data]) throws -> Data {
        let folder = URL(fileURLWithPath: "/tmp/kelpie-vsix-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        for (path, data) in files {
            let url = folder.appending(path: "extension/\(path)")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        }
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.currentDirectoryURL = folder
        zip.arguments = ["-q", "-r", "package.vsix", "extension"]
        try zip.run()
        zip.waitUntilExit()
        return try Data(contentsOf: folder.appending(path: "package.vsix"))
    }

    @Test func committedThemesComeFromTheRepositoryWithTheirIncludes() async throws {
        let hosts = RecordedHosts([
            "\(Self.raw)package.json": Self.manifest,
            "\(Self.raw)themes/mocha.json": Self.mocha,
            "\(Self.raw)themes/base.json": Self.base,
        ])

        let download = try await ThemeDownloads(transport: hosts).download("https://github.com/catppuccin/vscode")

        #expect(download.origin == "repository")
        #expect(download.extensionID == "catppuccin.catppuccin-vsc")
        #expect(download.files.keys.sorted() == ["themes/base.json", "themes/mocha.json"])
        #expect(hosts.requests.allSatisfy { $0.hasPrefix(Self.raw) })
    }

    /// Catppuccin, Dracula, GitHub and Gruvbox build their theme files at release, so the repository lists files it lacks.
    @Test func aMissingListedFileTakesTheWholeImportFromOpenVSX() async throws {
        let vsix = try Self.package(["package.json": Self.manifest, "themes/mocha.json": Self.mocha, "themes/base.json": Self.base])
        let link = "https://open-vsx.org/api/Catppuccin/catppuccin-vsc/3.19.0/file/Catppuccin.catppuccin-vsc-3.19.0.vsix"
        let hosts = RecordedHosts([
            "\(Self.raw)package.json": Self.manifest,
            "https://open-vsx.org/api/Catppuccin/catppuccin-vsc/latest": Data(#"{"version": "3.19.0", "files": {"download": "\#(link)"}}"#.utf8),
            link: vsix,
        ])

        let download = try await ThemeDownloads(transport: hosts).download("https://github.com/catppuccin/vscode")

        #expect(download.origin == "Open VSX 3.19.0")
        #expect(download.files["themes/mocha.json"] == Self.mocha && download.files["themes/base.json"] == Self.base)
        #expect(try VSCodeTheme.read("themes/mocha.json", uiTheme: nil) { try #require(download.files[$0]) }.colours.foreground.hexString == "#cdd6f4")
    }

    @Test func aFileMissingFromBothSaysWhere() async {
        let hosts = RecordedHosts(["\(Self.raw)package.json": Self.manifest])

        await #expect(throws: CommandError.invalidArguments(
            "a listed theme file is not in the repository, and Catppuccin.catppuccin-vsc is not on Open VSX",
        )) { try await ThemeDownloads(transport: hosts).download("https://github.com/catppuccin/vscode") }
    }

    @Test func noManifestSaysWhereItLooked() async {
        await #expect(throws: CommandError.invalidArguments("there is no package.json at packages/x of a/b")) {
            try await ThemeDownloads(transport: RecordedHosts([:])).download("https://github.com/a/b/tree/main/packages/x")
        }
    }

    @Test func aFileOverItsCapFailsTheImport() async {
        let big = Data(repeating: 0x20, count: ThemeDownloads.themeCap + 1)
        let hosts = RecordedHosts(["\(Self.raw)package.json": Self.manifest, "\(Self.raw)themes/mocha.json": big])

        await #expect(throws: CommandError.invalidArguments("mocha.json is larger than 4 MiB")) {
            try await ThemeDownloads(transport: hosts).download("https://github.com/catppuccin/vscode")
        }
    }

    @Test func anIncludeLoopStopsAfterItsFetches() async throws {
        let loop = Data(#"{"include": "./loop.json"}"#.utf8)
        let hosts = RecordedHosts(["\(Self.raw)package.json": Self.manifest, "\(Self.raw)themes/mocha.json": loop, "\(Self.raw)themes/loop.json": loop])

        _ = try await ThemeDownloads(transport: hosts).download("https://github.com/catppuccin/vscode")

        #expect(hosts.requests.count <= 1 + ThemeDownloads.fetchesPerTheme)
    }
}
