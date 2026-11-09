import Foundation
import KelpieCore
@testable import KelpieThemes
import Testing

private func atkRoot() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "kelpie-atk-\(UUID().uuidString)")
}

private func atkTheme(_ background: String = "#101010", terminal: Bool = false, include: String? = nil) -> Data {
    var colors: [String: String] = ["editor.background": background]
    if terminal { for key in VSCodeTheme.ansi { colors[key] = "#aa5500" } }
    var object: [String: Any] = ["type": "dark", "colors": colors, "tokenColors": []]
    if let include { object["include"] = include }
    return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

private func atkDownload(_ id: String, _ themes: [(String, String)], _ files: [String: Data]) -> ThemeDownload {
    ThemeDownload(
        extensionID: id, title: "Pack \(id)", url: "https://github.com/o/r", origin: "repository",
        themes: themes.map { .init(label: $0.0, uiTheme: nil, path: $0.1) }, files: files,
    )
}

private func atkSaveMessage(_ folder: ThemeFolder, _ download: ThemeDownload) -> String? {
    do {
        _ = try folder.save(download)
        return nil
    } catch {
        if case let .invalidArguments(text) = error { return text }
        return "\(error)"
    }
}

private func atkEntries(_ url: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted()
}

@Suite("Attacks on the themes folder") struct ThemeFolderAttackTests {
    @Test("Catches: a resave that fails halfway leaves a half-written folder or loses the earlier import")
    func failedResaveKeepsTheEarlierImport() throws {
        let root = atkRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = ThemeFolder(root: root)
        _ = try folder.save(atkDownload("acme.pack", [("Night", "themes/night.json")], ["themes/night.json": atkTheme("#101010")]))
        let before = folder.extensions()
        let clash = atkDownload(
            "acme.pack", [("Dawn", "themes/night.json")],
            ["themes/night.json": atkTheme("#eeeeee"), "themes/night.json/extra": Data("x".utf8)],
        )
        #expect(atkSaveMessage(folder, clash) != nil)
        #expect(folder.extensions() == before)
        #expect(ThemeFolder(root: root).extensions() == before)
        #expect(atkEntries(root) == ["acme.pack"])
        #expect(folder.colours(of: "night")?.background == RGB.hex(0x101010))
    }

    @Test("Catches: a hostile extension id names a folder outside the themes folder or a hidden one")
    func hostileExtensionIDs() {
        let root = atkRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = ThemeFolder(root: root)
        let ids = [
            "", ".", "..", "../x", "a/b", "a\\b", ".hidden", "a..b", "A.B", "a b", "a\u{0}b", "ａ.ｂ", "é.x", "a:b",
            String(repeating: "a", count: 201), "x.y/../../z",
        ]
        for id in ids {
            #expect(atkSaveMessage(folder, atkDownload(id, [("T", "t.json")], ["t.json": atkTheme()])) != nil, "\(id) was accepted")
        }
        #expect(atkEntries(root).isEmpty)
        #expect(folder.extensions().isEmpty)
    }

    @Test("Catches: an archive entry name or a file key that climbs out of the extension folder is written")
    func fileKeysCannotEscape() {
        let parent = atkRoot()
        let root = parent.appending(path: "themes")
        defer { try? FileManager.default.removeItem(at: parent) }
        let folder = ThemeFolder(root: root)
        for key in ["../escape.json", "a/../../escape.json", "/tmp/kelpie-atk-escape.json", "./t.json", "a//t.json", "t.json/.."] {
            let message = atkSaveMessage(folder, atkDownload("acme.pack", [("T", "t.json")], ["t.json": atkTheme(), key: Data("x".utf8)]))
            #expect(message != nil, "\(key) was accepted")
        }
        #expect(atkEntries(parent) == ["themes"])
        #expect(atkEntries(root).filter { !$0.hasPrefix(".") }.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: "/tmp/kelpie-atk-escape.json"))
    }

    @Test("Catches: a label that folds to something other than a safe id reaches a path or a Ghostty line")
    func foldedIDsAreAlwaysSafe() throws {
        let root = atkRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let labels = [
            "../../etc/passwd", "a\nb", "\"quoted\"", "Tema Ñandú", "暗黑", "🌙", String(repeating: "x", count: 300), "  ", ".", "con",
            "theme = evil", "Rosé Pine Moon", "ＦＵＬＬ ｗｉｄｔｈ", "-leading-", "A--B__C",
        ]
        let themes = labels.enumerated().map { ($0.element, "t\($0.offset).json") }
        let files = Dictionary(uniqueKeysWithValues: themes.map { ($0.1, atkTheme()) })
        let imported = try ThemeFolder(root: root).save(atkDownload("acme.pack", themes, files))
        #expect(imported.added.count == labels.count - imported.skipped.count)
        for id in imported.added {
            #expect(ThemeCatalog.isThemeID(id), "\(id) is no safe id")
            #expect(!id.hasPrefix("-") && !id.hasSuffix("-"))
        }
        #expect(imported.added.contains("rose-pine-moon"))
        #expect(Set(imported.added).count == imported.added.count)
    }

    @Test("Catches: an import takes a bundled editor id, Same as Terminal or the macOS pair, whose colours it can never replace")
    func everyBundledIDIsBuiltIn() {
        for id in ThemeLibrary.bundled.ids + [EditorThemes.sameAsTerminal, TerminalThemes.macOSLight, TerminalThemes.macOSDark] {
            #expect(ThemeFolder.isBuiltIn(id), "\(id) is bundled but an import may take it")
        }
    }

    @Test("Catches: a folder deleted in Finder leaves an extension nobody can remove from the list")
    func removeAfterTheFolderIsGone() throws {
        let root = atkRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = ThemeFolder(root: root)
        _ = try folder.save(atkDownload("acme.pack", [("One", "t.json")], ["t.json": atkTheme()]))
        try FileManager.default.removeItem(at: root.appending(path: "acme.pack"))
        _ = try? folder.remove(extension: "acme.pack")
        #expect(folder.extensions().isEmpty)
        #expect(folder.colours(of: "one") == nil)
    }

    @Test("Catches: a removal with a hostile name deletes a folder that is not an imported extension")
    func removeHostileNames() throws {
        let parent = atkRoot()
        let root = parent.appending(path: "themes")
        defer { try? FileManager.default.removeItem(at: parent) }
        try FileManager.default.createDirectory(at: parent.appending(path: "victim"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appending(path: "other.pack"), withIntermediateDirectories: true)
        let folder = ThemeFolder(root: root)
        _ = try folder.save(atkDownload("acme.pack", [("One", "t.json")], ["t.json": atkTheme()]))
        for id in ["..", ".", "", "../victim", "other.pack", "ACME.PACK", "acme.pack/"] {
            #expect((try? folder.remove(extension: id)) == nil, "\(id) was removed")
        }
        #expect(atkEntries(parent) == ["themes", "victim"])
        #expect(atkEntries(root) == ["acme.pack", "other.pack"])
    }

    @Test("Catches: a source.json on disk whose theme path climbs into a sibling extension reads its files")
    func scanRefusesPathsOutsideTheFolder() throws {
        let root = atkRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = FileManager.default
        try manager.createDirectory(at: root.appending(path: "victim.pack"), withIntermediateDirectories: true)
        try atkTheme("#abcdef").write(to: root.appending(path: "victim.pack/secret.json"))
        try manager.createDirectory(at: root.appending(path: "evil.pack"), withIntermediateDirectories: true)
        for (index, path) in ["../victim.pack/secret.json", "/\(root.path)/victim.pack/secret.json", "a/../../victim.pack/secret.json"].enumerated() {
            let source = ImportedExtension(
                extensionID: "evil.pack", title: "Evil", url: "", origin: "repository",
                themes: [.init(id: "stolen\(index)", title: "Stolen", uiTheme: nil, path: path, isDark: true, hasTerminal: false)],
            )
            try JSONEncoder().encode(source).write(to: root.appending(path: "evil.pack/source.json"))
            let folder = ThemeFolder(root: root)
            #expect(folder.colours(of: "stolen\(index)") == nil, "\(path) was read")
            #expect(folder.extensions().isEmpty)
        }
    }

    @Test("Catches: a theme that includes a file in another directory loses its colours after a restart")
    func includesSurviveARestart() throws {
        let root = atkRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = ThemeFolder(root: root)
        let download = atkDownload(
            "acme.pack", [("Deep", "./themes/dark/../dark/deep.json")],
            ["themes/dark/deep.json": atkTheme("#303030", include: "../shared/base.json"), "themes/shared/base.json": atkTheme("#404040", terminal: true)],
        )
        let imported = try folder.save(download)
        let reopened = ThemeFolder(root: root)
        #expect(imported.added == ["deep"])
        #expect(reopened.extensions() == folder.extensions())
        #expect(reopened.colours(of: "deep") == folder.colours(of: "deep"))
        #expect(reopened.extensions().first?.themes.first?.path == "themes/dark/deep.json")
        #expect(reopened.colours(of: "deep")?.terminal != nil)
    }
}


@Suite struct TerminalOnlyImportAttackTests {
    private static let ansi = [
        "Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White",
        "BrightBlack", "BrightRed", "BrightGreen", "BrightYellow", "BrightBlue", "BrightMagenta", "BrightCyan", "BrightWhite",
    ]

    private func theme(background: String, withTerminal: Bool) -> Data {
        var colors = ["editor.background": background, "editor.foreground": "#eeeeee"]
        if withTerminal { for name in Self.ansi { colors["terminal.ansi\(name)"] = "#0a0b0c" } }
        let body: [String: Any] = ["type": "dark", "colors": colors]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    private func download(_ id: String, _ labels: [String], background: String = "#112233", withTerminal: Bool = false) -> ThemeDownload {
        var files: [String: Data] = [:]
        let themes = labels.enumerated().map { index, label -> ThemeDownload.Theme in
            files["themes/\(index).json"] = theme(background: background, withTerminal: withTerminal)
            return ThemeDownload.Theme(label: label, uiTheme: "vs-dark", path: "./themes/\(index).json")
        }
        return ThemeDownload(extensionID: id, title: id, url: "https://github.com/x/\(id)", origin: "repository", themes: themes, files: files)
    }

    private func folder() throws -> (ThemeFolder, URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "tonly-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return (ThemeFolder(root: root), root)
    }

    private var terminalOnlyIDs: [String] {
        let editor = Set(ThemeCatalog.bundled.choices(for: .editor).map(\.value))
        return TerminalThemes.choices.map(\.value).filter { !editor.contains($0) }
    }

    @Test func theNineTerminalOnlyIdsAreTheOnesNoBundledFileColours() {
        #expect(terminalOnlyIDs.count == 9)
        for id in terminalOnlyIDs {
            #expect(ThemeLibrary.bundled.colours(of: id) == nil, "Catches: a bundled VS Code file under \(id) would shadow the import")
        }
    }

    @Test func everyTerminalOnlyIdTakesItsVSCodeColoursAndSurvivesRelaunch() throws {
        let (store, root) = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let labels = terminalOnlyIDs.map { $0.split(separator: "-").map { $0.capitalized }.joined(separator: "  ") }
        let result = try store.save(download("pub.all", labels, background: "#102030", withTerminal: true))
        #expect(Set(result.added) == Set(terminalOnlyIDs), "Catches: one terminal-only id still refused as built in; skipped \(result.skipped)")
        let relaunched = ThemeFolder(root: root)
        for id in terminalOnlyIDs {
            #expect(relaunched.colours(of: id)?.background == store.colours(of: id)?.background)
            #expect(relaunched.colours(of: id) != nil, "Catches: launch scan drops \(id)")
        }
    }

    @Test func reservedLabelsInDisguiseStayRefused() throws {
        let (store, root) = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let labels = [
            "TERMINAL", "macOS Light", "MACOS-DARK", "Rosé Pine", "Tokyo  Night", "ＤＲＡＣＵＬＡ", "Nord", "Solarized_Light",
            "GitHub Dark", "Catppuccin Latte",
        ]
        let result = try store.save(download("pub.disguise", labels + ["Minimal Kiwi"]))
        #expect(result.added == ["minimal-kiwi"], "Catches: narrowed rule lets a reserved id through; added \(result.added)")
        #expect(result.skipped.count == labels.count)
        #expect(store.extensions().first?.themes.map(\.id) == ["minimal-kiwi"])
    }

    @Test func aPlantedFolderNamingAReservedIdLoadsNoShadow() throws {
        let (store, root) = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try store.save(download("pub.good", ["Minimal Kiwi"]))
        let planted = root.appending(path: "pub.planted")
        try FileManager.default.createDirectory(at: planted, withIntermediateDirectories: true)
        try theme(background: "#ffffff", withTerminal: false).write(to: planted.appending(path: "t.json"))
        let entries = ["terminal", "macos-dark", "macos-light", "dracula", "minimal-kiwi"].map {
            ImportedExtension.Theme(id: $0, title: $0, uiTheme: "vs-dark", path: "t.json", isDark: true, hasTerminal: false)
        }
        let source = ImportedExtension(extensionID: "pub.planted", title: "P", url: "u", origin: "o", themes: entries)
        try JSONEncoder().encode(source).write(to: planted.appending(path: "source.json"))
        let relaunched = ThemeFolder(root: root)
        let all = relaunched.extensions().flatMap { $0.themes.map(\.id) }
        #expect(all.sorted() == ["minimal-kiwi"], "Catches: scan keeps reserved ids \(all)")
        #expect(relaunched.colours(of: "terminal") == nil)
        #expect(relaunched.colours(of: "macos-dark") == nil)
    }

    @Test func aSecondExtensionCannotTakeTheTerminalOnlyIdOfTheFirst() throws {
        let (store, root) = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try store.save(download("pub.first", ["Minimal Kiwi"], background: "#111111"))
        #expect(throws: CommandError.self) { try store.save(download("pub.second", ["minimal kiwi"], background: "#999999")) }
        #expect(store.colours(of: "minimal-kiwi")?.background == ThemeFolder(root: root).colours(of: "minimal-kiwi")?.background)
    }

    @Test func removingTheImportLeavesTheTerminalRowAndFreesTheEditorRow() throws {
        let (store, root) = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try store.save(download("pub.kiwi", ["Minimal Kiwi"], withTerminal: true))
        let withIt = ThemeCatalog(extensions: store.extensions())
        #expect(withIt.choices(for: .editor).filter { $0.value == "minimal-kiwi" }.count == 1)
        #expect(withIt.choices(for: .terminal).filter { $0.value == "minimal-kiwi" }.count == 1)
        try store.remove(extension: "pub.kiwi")
        let without = ThemeCatalog(extensions: store.extensions())
        #expect(!without.contains("minimal-kiwi", for: .editor), "Catches: removed import still offered")
        #expect(without.contains("minimal-kiwi", for: .terminal), "Catches: removing the import drops the bundled terminal row")
        #expect(store.colours(of: "minimal-kiwi") == nil)
    }

    @Test func reimportWithoutTheTerminalOnlyThemeDropsItsColours() throws {
        let (store, root) = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try store.save(download("pub.kiwi", ["Minimal Kiwi", "Other"]))
        _ = try store.save(download("pub.kiwi", ["Other"]))
        #expect(store.colours(of: "minimal-kiwi") == nil, "Catches: stale colours kept after a reimport")
        #expect(ThemeFolder(root: root).colours(of: "minimal-kiwi") == nil)
    }
}
