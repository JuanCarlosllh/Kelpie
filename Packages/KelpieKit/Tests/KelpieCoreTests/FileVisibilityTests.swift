import KelpieCore
import Testing

/// The tree hides entries by these rules, so a wrong default buries the code under build output or hides the config the user came for.
struct FileVisibilityTests {
    private func entry(_ name: String, ignored: Bool = false) -> FolderEntry {
        FolderEntry(name: name, path: "/r/\(name)", isFolder: false, isIgnored: ignored)
    }

    @Test func unsetSettingsShowHiddenFilesAndHideIgnoredOnes() {
        #expect(FileVisibility() == FileVisibility(showsHidden: true, showsIgnored: false))
    }

    @Test func storedSettingsWin() throws {
        let values = try SettingValues().setting("files.show-hidden", to: "false").setting("files.show-ignored", to: "true")

        #expect(FileVisibility(values: values) == FileVisibility(showsHidden: false, showsIgnored: true))
    }

    @Test func aDotNameIsHiddenOnlyWhenHiddenFilesAreOff() {
        #expect(FileVisibility(showsHidden: true, showsIgnored: false).shows(entry(".github")))
        #expect(!FileVisibility(showsHidden: false, showsIgnored: true).shows(entry(".github")))
        #expect(FileVisibility(showsHidden: false, showsIgnored: false).shows(entry("README.md")))
    }

    @Test func anIgnoredEntryShowsOnlyWhenIgnoredFilesAreOnAndADotOneNeedsBoth() {
        #expect(!FileVisibility(showsHidden: true, showsIgnored: false).shows(entry("build", ignored: true)))
        #expect(FileVisibility(showsHidden: false, showsIgnored: true).shows(entry("build", ignored: true)))
        #expect(!FileVisibility(showsHidden: false, showsIgnored: true).shows(entry(".env", ignored: true)))
        #expect(FileVisibility(showsHidden: true, showsIgnored: true).shows(entry(".env", ignored: true)))
    }
}
