import Foundation
import KelpieCore

public extension SettingsModel {
    /// One import runs at a time, so two saves of one extension never race in the themes folder.
    func addTheme(_ url: String) async throws {
        guard let themeStore, let themeImporter else { throw CommandError.invalidArguments("this build cannot import themes") }
        guard !isImportingTheme else { throw CommandError.invalidArguments("a theme import is already running") }
        isImportingTheme = true
        themeProblem = nil
        defer { isImportingTheme = false }
        do {
            lastThemeImport = try await themeStore.save(themeImporter.download(url))
        } catch {
            themeProblem = (error as? CommandError).flatMap(\.reason) ?? String(describing: error)
            throw error
        }
        refreshThemes()
    }

    /// A setting that names a removed theme stays in the file and reads as unset, so a reimport brings it back.
    func removeTheme(_ extensionID: String) throws {
        guard let themeStore else { throw CommandError.invalidArguments("this build cannot import themes") }
        do {
            try themeStore.remove(extension: extensionID)
        } catch {
            themeProblem = error.reason
            throw error
        }
        themeProblem = nil
        if lastThemeImport?.extensionID == extensionID { lastThemeImport = nil }
        refreshThemes()
    }

    internal var themesSnapshot: ThemesSnapshot {
        ThemesSnapshot(extensions: importedExtensions, isImporting: isImportingTheme, problem: themeProblem, lastImport: lastThemeImport)
    }

    private func refreshThemes() {
        importedExtensions = themeStore?.extensions() ?? []
        themes = ThemeCatalog(extensions: importedExtensions)
        editors.restyle(EditorSettings(values: values, catalog: themes))
        do {
            try terminal.apply(values)
        } catch {
            Log.themes.error("The terminals kept their theme after a theme change: \(String(describing: error), privacy: .public)")
        }
    }
}
