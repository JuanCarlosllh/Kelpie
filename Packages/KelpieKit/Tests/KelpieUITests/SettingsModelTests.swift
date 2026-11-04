import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieTerminal
@testable import KelpieUI
import Testing

@MainActor
private final class ShownFileList: FileListConfiguring {
    private(set) var visibilities: [FileVisibility] = []

    func apply(_ visibility: FileVisibility) {
        visibilities.append(visibility)
    }
}

@MainActor
private final class ShownReviews: ReviewConfiguring {
    private(set) var layouts: [DiffLayout] = []

    func apply(_ layout: DiffLayout) {
        layouts.append(layout)
    }

    private(set) var options: [DiffOptions] = []

    func apply(_ options: DiffOptions) {
        self.options.append(options)
    }
}

@MainActor
private final class ShownEditors: EditorConfiguring {
    private(set) var settings: [EditorSettings] = []

    func apply(_ settings: EditorSettings) {
        self.settings.append(settings)
    }
}

/// Records what reaches the terminal engine, so a test can tell that a key outside the terminal never reloads it.
@MainActor
private final class CountedTerminal: TerminalConfiguring {
    private(set) var applies = 0
    private(set) var lookups: [SettingKey] = []

    func apply(_: SettingValues) throws(TerminalError) {
        applies += 1
    }

    func inherited(_ key: SettingKey) -> InheritedSetting {
        lookups.append(key)
        return InheritedSetting(value: nil, isFromGhosttyConfig: false)
    }
}

@MainActor
private final class ShownReaders: MarkdownConfiguring {
    private(set) var widths: [MarkdownWidth] = []

    func apply(_ width: MarkdownWidth) {
        widths.append(width)
    }
}

@MainActor
private final class ShownIcons: AppIconConfiguring {
    private(set) var styles: [AppIconStyle] = []

    func apply(_ style: AppIconStyle) {
        styles.append(style)
    }
}

@MainActor
struct SettingsModelTests {
    private let folder: URL
    private let file: SettingsFile
    private let terminals: GhosttyTerminals
    private let fileList = ShownFileList()
    private let reviews = ShownReviews()
    private let editors = ShownEditors()
    private let readers = ShownReaders()
    private let icons = ShownIcons()

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        file = SettingsFile(url: folder.appendingPathComponent("Kelpie/settings.json"))
        terminals = GhosttyTerminals(environment: ["KELPIE_GHOSTTY_USER_CONFIG": "off"], settings: file.ghosttyURL, values: file.load())
    }

    private func model(store: (any SettingsStoring)? = nil, terminal: (any TerminalConfiguring)? = nil) -> SettingsModel {
        SettingsModel(
            values: file.load(), store: store ?? file, terminal: terminal ?? terminals, files: fileList, reviews: reviews, editors: editors,
            readers: readers, icons: icons,
        )
    }

    @Test func anEditorValueReachesTheEditors() throws {
        try model().set("editor.font-size", to: "20")

        #expect(editors.settings.last?.fontSize == 20)
    }

    /// Same as Terminal is the default, so a terminal theme must restyle open files too.
    @Test func aTerminalThemeReachesTheEditorsUnderSameAsTerminal() throws {
        try model().set("terminal.theme-dark", to: "nord")

        #expect(editors.settings.last?.darkTheme == "nord")
    }

    /// Every terminal reloads its config on an apply, so a font size stepper in the editor must never cause one.
    @Test func onlyATerminalKeyReloadsTheTerminals() throws {
        let terminal = CountedTerminal()
        let settings = model(terminal: terminal)

        try settings.set("editor.font-size", to: "20")
        try settings.set("diff.layout", to: "split")
        try settings.set("files.show-hidden", to: "false")
        try settings.set("markdown.width", to: "wide")
        #expect(terminal.applies == 0)

        try settings.set("terminal.font-size", to: "15")
        #expect(terminal.applies == 1)
    }

    @Test func diffOptionsReachTheReviews() throws {
        try model().set("diff.context-lines", to: "10")

        #expect(reviews.options.last == DiffOptions(contextLines: 10, ignoresWhitespace: false))
    }

    @Test func anEditorSettingNeverAsksGhosttyForItsValue() {
        let terminal = CountedTerminal()
        let settings = model(terminal: terminal)

        #expect(settings.inherited("editor.font-family") == InheritedSetting(value: nil, isFromGhosttyConfig: false))
        #expect(settings.inherited("editor.font-size").value == .number(13))
        #expect(terminal.lookups.isEmpty)
    }

    @Test func theFileListTogglesShowTheirOwnDefaultsAndNotGhosttys() {
        let settings = model()

        #expect(settings.shown("files.show-hidden") == .bool(true))
        #expect(settings.shown("files.show-ignored") == .bool(false))
        #expect(!settings.inherited("files.show-hidden").isFromGhosttyConfig)
    }

    /// The menu's checkmarks and the tree both follow the window, so a change made anywhere must reach it.
    @Test func aFileListToggleReachesTheWindowAndSurvivesARelaunch() throws {
        try model().set("files.show-ignored", to: "true")

        #expect(fileList.visibilities.last == FileVisibility(showsHidden: true, showsIgnored: true))
        #expect(model().values.effective("files.show-ignored") == .bool(true))

        try model().reset("files.show-ignored")
        #expect(fileList.visibilities.last == FileVisibility())
    }

    /// The toggle in each review header and the Settings window both write the layout, so every review must follow it.
    @Test func theDiffLayoutReachesTheReviewsAndResetsToUnified() throws {
        #expect(model().shown("diff.layout") == .string("unified"))

        try model().set("diff.layout", to: "split")
        #expect(reviews.layouts.last == .split)
        #expect(DiffLayout(values: model().values) == .split)

        try model().reset("diff.layout")
        #expect(reviews.layouts.last == .unified)
    }

    @Test func aDiffLayoutOutsideItsChoicesFailsAndNamesThem() {
        #expect {
            try model().set("diff.layout", to: "sideways")
        } throws: { error in
            String(describing: error).contains("one of unified or split")
        }
    }

    @Test func aReaderWidthReachesTheReadersAndSurvivesARelaunch() throws {
        try model().set("markdown.width", to: "wide")

        #expect(readers.widths.last == .wide)
        #expect(model().values.effective("markdown.width") == .string("wide"))
        #expect(model().shown("markdown.width") == .string("wide"))

        try model().reset("markdown.width")
        #expect(readers.widths.last == .medium)
        #expect(model().shown("markdown.width") == .string("medium"))
    }

    /// The Dock shows the icon of the running app, so a pick must replace it at once and Automatic must give it back.
    @Test func anIconColourReachesTheDockAndAutomaticGivesItBack() throws {
        try model().set("general.app-icon", to: "night")
        #expect(icons.styles.last == .night)

        try model().reset("general.app-icon")
        #expect(icons.styles.last == .automatic)
        #expect(model().shown("general.app-icon") == .string("automatic"))
    }

    @Test func aChangedValueIsThereAfterARelaunch() throws {
        try model().set("terminal.font-size", to: "16")

        #expect(model().values.effective("terminal.font-size") == .number(16))
        #expect(terminals.liveValue(of: "terminal.font-size") == .number(16))
    }

    @Test func aRejectedValueChangesNothingAndTellsItsRowWhy() throws {
        let settings = model()
        try settings.set("terminal.font-size", to: "16")

        #expect(throws: CommandError.self) { try settings.set("terminal.font-size", to: "500") }

        #expect(settings.values.effective("terminal.font-size") == .number(16))
        #expect(file.load().effective("terminal.font-size") == .number(16))
        #expect(settings.failures["terminal.font-size"] == "terminal.font-size must be a number from 6 to 72 pt in steps of 0.5")
        try settings.set("terminal.font-size", to: "17")
        #expect(settings.failures["terminal.font-size"] == nil)
    }

    @Test func whenTheFileCannotBeWrittenTheTerminalsKeepTheirValue() throws {
        let blocker = folder.appendingPathComponent("file")
        try Data().write(to: blocker)
        let settings = model(store: SettingsFile(url: blocker.appendingPathComponent("settings.json")))

        #expect(throws: SettingsStoreError.saveFailed) { try settings.set("terminal.font-size", to: "16") }

        #expect(settings.values == SettingValues())
        #expect(terminals.liveValue(of: "terminal.font-size") == .number(13))
        #expect(settings.failures["terminal.font-size"] == SettingsStoreError.saveFailed.description)
    }

    @Test func aResetDropsTheKeyAndTheRowShowsWhatGhosttyUses() throws {
        let settings = model()
        try settings.set("terminal.font-size", to: "16")

        try settings.reset("terminal.font-size")

        #expect(file.load().stored["terminal.font-size"] == nil)
        #expect(settings.shown("terminal.font-size") == .number(13))
        #expect(terminals.liveValue(of: "terminal.font-size") == .number(13))
    }

    @Test func typingShowsResultsAndClearingReturnsToTheSection() {
        let settings = model()

        settings.query = "cur bl"
        #expect(settings.results?.map { $0.settings.map(\.key) } == [["terminal.cursor-blink"]])

        settings.query = ""
        #expect(settings.results == nil)
        #expect(settings.section == .terminal)
    }

    @Test func openingAtASettingClearsTheSearchAndSelectsItsSection() throws {
        let settings = model()
        settings.query = "font"

        try settings.open(at: "terminal.cursor-style")

        #expect(settings.query == "")
        #expect(settings.section == .terminal)
        #expect(throws: CommandError.invalidArguments("unknown setting terminal.nope")) { try settings.open(at: "terminal.nope") }
    }
}
