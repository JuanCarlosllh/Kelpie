import Foundation
import KelpieCore
import KelpieStore
import KelpieThemes
@testable import KelpieUI
import Testing

/// Serves a recorded download in place of GitHub and Open VSX.
private struct ServedDownload: ThemeImporting {
    let result: Result<ThemeDownload, CommandError>

    func download(_: String) async throws(CommandError) -> ThemeDownload {
        try result.get()
    }
}

/// Holds the download until the test lets it go, so a second import can start while the first runs.
private final class HeldDownload: ThemeImporting {
    private let gate: AsyncStream<Void>
    let release: AsyncStream<Void>.Continuation
    private let served: ThemeDownload

    init(_ served: ThemeDownload) {
        (gate, release) = AsyncStream.makeStream()
        self.served = served
    }

    func download(_: String) async throws(CommandError) -> ThemeDownload {
        for await _ in gate { break }
        return served
    }
}

@MainActor
struct SettingsModelThemeTests {
    private static let url = "https://github.com/rose-pine/vscode"
    private static let moon = ThemeDownload(
        extensionID: "rose-pine.rose-pine-vscode", title: "Rosé Pine", url: url, origin: "repository",
        themes: [ThemeDownload.Theme(label: "Rosé Pine Moon", uiTheme: "vs-dark", path: "moon.json")],
        files: ["moon.json": Data(#"{"type": "dark"}"#.utf8)],
    )

    private let root = URL(fileURLWithPath: "/tmp/kelpie-model-themes-\(UUID().uuidString)")
    private let editors = ShownEditors()
    private let terminal = CountedTerminal()

    private func model(_ importer: any ThemeImporting) -> SettingsModel {
        SettingsModel(
            values: SettingValues(), store: SettingsFile(url: root.appending(path: "settings.json")), terminal: terminal, files: ShownFileList(),
            reviews: ShownReviews(), editors: editors, readers: ShownReaders(), icons: ShownIcons(), secrets: KeptSecrets(), jira: ShownJira(),
            themeStore: ThemeFolder(root: root.appending(path: "themes")), themeImporter: importer,
        )
    }

    private func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }

    @Test func anImportJoinsTheRowsReloadsTheTerminalsAndShowsInState() async throws {
        defer { cleanUp() }
        let model = model(ServedDownload(result: .success(Self.moon)))

        try await model.addTheme(Self.url)

        #expect(model.themes.contains("rose-pine-moon", for: .editor))
        #expect(model.importedExtensions.map(\.themes.count) == [1])
        #expect(terminal.applies == 1)
        let state = SettingsWindow(model: model, registry: CommandRegistry()).snapshot().themes
        #expect(state.extensions.map(\.extensionID) == ["rose-pine.rose-pine-vscode"])
        #expect(state.lastImport?.added == ["rose-pine-moon"])
        #expect(!state.isImporting && state.problem == nil)
        try model.set("editor.theme-dark", to: "rose-pine-moon")
        #expect(editors.settings.last?.darkTheme == "rose-pine-moon")
    }

    @Test func aFailedImportKeepsTheRowsAndSaysWhy() async {
        defer { cleanUp() }
        let refusal = CommandError.invalidArguments("there is no package.json at the root of a/b")
        let model = model(ServedDownload(result: .failure(refusal)))

        await #expect(throws: refusal) { try await model.addTheme("https://github.com/a/b") }

        #expect(model.themes == .bundled)
        #expect(model.themesSnapshot.problem == "there is no package.json at the root of a/b")
        #expect(!model.isImportingTheme && terminal.applies == 0)
    }

    /// The setting stays in the file, so a reimport brings the choice back, while the editor follows the terminal meanwhile.
    @Test func aRemovalDropsTheThemesAndASettingNamingOneReadsAsUnset() async throws {
        defer { cleanUp() }
        let model = model(ServedDownload(result: .success(Self.moon)))
        try await model.addTheme(Self.url)
        try model.set("editor.theme-dark", to: "rose-pine-moon")

        try model.removeTheme("rose-pine.rose-pine-vscode")

        #expect(!model.themes.contains("rose-pine-moon", for: .editor) && model.importedExtensions.isEmpty)
        #expect(model.themesSnapshot.lastImport == nil)
        #expect(editors.settings.last?.darkTheme == TerminalThemes.macOSDark)
        #expect(model.values.effective("editor.theme-dark") == .string("rose-pine-moon"))
        #expect(throws: CommandError.self) { try model.removeTheme("rose-pine.rose-pine-vscode") }
        #expect(model.themesSnapshot.problem?.hasPrefix("no imported extension rose-pine.rose-pine-vscode") == true)
    }

    @Test func aSecondImportWhileOneRunsFails() async throws {
        defer { cleanUp() }
        let held = HeldDownload(Self.moon)
        let model = model(held)
        let first = Task { try await model.addTheme(Self.url) }
        while !model.isImportingTheme { await Task.yield() }

        await #expect(throws: CommandError.invalidArguments("a theme import is already running")) { try await model.addTheme(Self.url) }

        held.release.yield()
        try await first.value
        #expect(model.themes.contains("rose-pine-moon", for: .terminal) == false)
        #expect(model.themes.contains("rose-pine-moon", for: .editor))
    }
}
