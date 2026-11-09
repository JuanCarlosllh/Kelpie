import Foundation
import KelpieCore
@testable import KelpieThemes
import Testing

struct ThemeFolderTests {
    private let root = URL(fileURLWithPath: "/tmp/kelpie-theme-folder-\(UUID().uuidString)")

    private static func theme(_ background: String) -> Data {
        Data(#"{"type": "dark", "colors": {"editor.background": "\#(background)"}}"#.utf8)
    }

    private static func download(
        _ extensionID: String = "rose-pine.rose-pine-vscode", title: String = "Rosé Pine", themes: [(label: String, path: String)],
        files: [String: Data]? = nil,
    ) -> ThemeDownload {
        ThemeDownload(
            extensionID: extensionID, title: title, url: "https://github.com/rose-pine/vscode", origin: "repository",
            themes: themes.map { ThemeDownload.Theme(label: $0.label, uiTheme: "vs-dark", path: $0.path) },
            files: files ?? Dictionary(uniqueKeysWithValues: themes.map { ($0.path, theme("#232136")) }),
        )
    }

    private func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }

    @Test func aSavedExtensionIsListedColouredAndKeptForTheNextLaunch() throws {
        defer { cleanUp() }
        let folder = ThemeFolder(root: root)

        let result = try folder.save(Self.download(themes: [("Rosé Pine Moon", "themes/moon.json")]))

        #expect(result.added == ["rose-pine-moon"])
        #expect(folder.colours(of: "rose-pine-moon")?.background.hexString == "#232136")
        let relaunched = ThemeFolder(root: root)
        #expect(relaunched.extensions().flatMap(\.themes).map(\.id) == ["rose-pine-moon"])
        #expect(ThemeCatalog(extensions: relaunched.extensions()).contains("rose-pine-moon", for: .editor))
        #expect(relaunched.colours(of: "nord") != nil, "bundled themes still load")
    }

    /// A reimport may drop a theme, so the old folder must go whole rather than keep its files beside the new ones.
    @Test func aResaveReplacesTheWholeFolder() throws {
        defer { cleanUp() }
        let folder = ThemeFolder(root: root)
        _ = try folder.save(Self.download(themes: [("Moon", "themes/moon.json")]))

        _ = try folder.save(Self.download(themes: [("Dawn Two", "themes/dawn.json")]))

        #expect(folder.extensions().flatMap(\.themes).map(\.id) == ["dawn-two"])
        #expect(folder.colours(of: "moon") == nil)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "rose-pine.rose-pine-vscode/themes/moon.json").path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["rose-pine.rose-pine-vscode"])
    }

    @Test func aBuiltInIdIsSkippedAndAnIdOfAnotherExtensionFails() throws {
        defer { cleanUp() }
        let folder = ThemeFolder(root: root)
        _ = try folder.save(Self.download(themes: [("Moon", "moon.json")]))

        let result = try folder.save(Self.download("other.themes", title: "Other", themes: [("Nord", "a.json"), ("Moon", "b.json"), ("Dusk", "c.json")]))

        #expect(result.added == ["dusk"])
        #expect(result.skipped["Nord"] == "nord is built into Kelpie")
        #expect(result.skipped["Moon"] == "moon belongs to Rosé Pine")
    }

    /// Minimal Kiwi has only a Ghostty palette in Kelpie, so its VS Code version is the one way to colour the editor with it.
    @Test func aTerminalOnlyIdJoinsTheEditorAndSurvivesARelaunch() throws {
        defer { cleanUp() }
        let folder = ThemeFolder(root: root)

        let result = try folder.save(Self.download("kiwi.minimal-kiwi", title: "Minimal Kiwi", themes: [("Minimal Kiwi", "kiwi.json")]))

        #expect(result.added == ["minimal-kiwi"] && result.skipped.isEmpty)
        #expect(folder.colours(of: "minimal-kiwi")?.background.hexString == "#232136")
        let relaunched = ThemeFolder(root: root)
        #expect(relaunched.colours(of: "minimal-kiwi")?.background.hexString == "#232136")
        #expect(ThemeCatalog(extensions: relaunched.extensions()).contains("minimal-kiwi", for: .editor))
    }

    @Test func anImportWithNothingReadableFailsAndKeepsTheEarlierOne() throws {
        defer { cleanUp() }
        let folder = ThemeFolder(root: root)
        _ = try folder.save(Self.download(themes: [("Moon", "moon.json")]))

        #expect(throws: CommandError.self) {
            try folder.save(Self.download(themes: [("Moon", "moon.json")], files: ["moon.json": Data("{\"colors\": ".utf8)]))
        }
        #expect(ThemeFolder(root: root).colours(of: "moon")?.background.hexString == "#232136")
    }

    @Test func removalDropsTheEntriesAndTheFolderAndAnUnknownExtensionFails() throws {
        defer { cleanUp() }
        let folder = ThemeFolder(root: root)
        _ = try folder.save(Self.download(themes: [("Moon", "moon.json")]))

        try folder.remove(extension: "rose-pine.rose-pine-vscode")

        #expect(folder.extensions().isEmpty && folder.colours(of: "moon") == nil)
        #expect(ThemeFolder(root: root).extensions().isEmpty)
        #expect(throws: CommandError.self) { try folder.remove(extension: "rose-pine.rose-pine-vscode") }
    }

    @Test func anUnreadableThemeIsLeftOutWhenTheFolderOpens() throws {
        defer { cleanUp() }
        _ = try ThemeFolder(root: root).save(Self.download(themes: [("Moon", "moon.json"), ("Dawn", "dawn.json")]))
        try Data("[".utf8).write(to: root.appending(path: "rose-pine.rose-pine-vscode/moon.json"))

        #expect(ThemeFolder(root: root).extensions().flatMap(\.themes).map(\.id) == ["dawn"])
    }

    @Test(arguments: ["../outside", ".hidden", "a/b", "", "Upper.Case"])
    func anExtensionIdThatCannotNameAFolderInTheRootFails(id: String) {
        defer { cleanUp() }
        #expect(throws: CommandError.self) { try ThemeFolder(root: root).save(Self.download(id, themes: [("Moon", "moon.json")])) }
        #expect(!FileManager.default.fileExists(atPath: root.deletingLastPathComponent().appending(path: "outside").path))
    }

    @Test func aFileOutsideTheExtensionFailsTheImport() {
        defer { cleanUp() }
        let files = ["moon.json": Self.theme("#232136"), "../escape.json": Self.theme("#000000")]
        #expect(throws: CommandError.self) { try ThemeFolder(root: root).save(Self.download(themes: [("Moon", "moon.json")], files: files)) }
        #expect(!FileManager.default.fileExists(atPath: root.deletingLastPathComponent().appending(path: "escape.json").path))
    }

    @Test(arguments: [("Rosé Pine Moon", "rose-pine-moon"), ("GitHub Dark (Beta)", "github-dark-beta"), ("  Tokyo  Night  ", "tokyo-night"), ("東京", "")])
    func labelsFoldToIds(label: String, id: String) {
        #expect(ThemeFolder.id(for: label) == id)
    }

    @Test func aLabelWithoutLettersTakesTheExtensionAndItsPlace() throws {
        defer { cleanUp() }
        #expect(try ThemeFolder(root: root).save(Self.download(themes: [("東京", "t.json")])).added == ["rose-pine-rose-pine-vscode-1"])
    }

    @Test func theFolderComesFromTheEnvironmentOrApplicationSupport() {
        #expect(ThemeFolder.resolve(environment: ["KELPIE_THEMES": "/tmp/t"], home: "/Users/me", variant: "debug").root.path == "/tmp/t")
        #expect(ThemeFolder.resolve(environment: ["KELPIE_THEMES": ""], home: "/Users/me", variant: "debug").root.path
            == "/Users/me/Library/Application Support/Kelpie/themes-debug")
    }
}

extension ThemeFolderTests {
    @Test("Catches: themes past the 50th vanish from the result without a reason, or a skipped one is still written")
    func aThemePastTheFiftiethIsSkippedWithItsReason() throws {
        defer { cleanUp() }
        let folder = ThemeFolder(root: root)
        let themes = (1 ... 52).map { (label: "Shade \($0)", path: "themes/\($0).json") }

        let result = try folder.save(Self.download(themes: themes))

        #expect(result.added.count == 50 && result.added.last == "shade-50")
        #expect(result.skipped.keys.sorted() == ["Shade 51", "Shade 52"])
        #expect(result.skipped["Shade 51"]?.contains("50") == true)
        #expect(folder.colours(of: "shade-51") == nil)
        #expect(ThemeFolder(root: root).extensions().flatMap(\.themes).count == 50)
    }
}
