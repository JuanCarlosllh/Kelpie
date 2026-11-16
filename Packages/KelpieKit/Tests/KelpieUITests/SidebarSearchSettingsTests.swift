import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieTerminal
@testable import KelpieUI
import Testing

@MainActor
final class ShownSidebarSearch: SidebarSearchConfiguring {
    private(set) var visibilities: [SidebarSearchVisibility] = []

    func apply(_ visibility: SidebarSearchVisibility) {
        visibilities.append(visibility)
    }
}

@MainActor
struct SidebarSearchSettingsTests {
    private let file: SettingsFile
    private let terminals: GhosttyTerminals
    private let sidebar = ShownSidebarSearch()

    init() throws {
        let folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        file = SettingsFile(url: folder.appendingPathComponent("Kelpie/settings.json"))
        terminals = GhosttyTerminals(environment: ["KELPIE_GHOSTTY_USER_CONFIG": "off"], settings: file.ghosttyURL, values: file.load())
    }

    private func settings() -> SettingsModel {
        SettingsModel(
            values: file.load(), store: file, terminal: terminals, files: ShownFileList(), reviews: ShownReviews(), editors: ShownEditors(),
            readers: ShownReaders(), icons: ShownIcons(), secrets: KeptSecrets(), jira: ShownJira(), sidebar: sidebar,
        )
    }

    @Test func theFieldShowsByDefault() {
        #expect(SidebarSearchVisibility() == SidebarSearchVisibility(isShown: true))
    }

    @Test func theToggleReachesTheWindowAndResetsToShown() throws {
        try settings().set("general.sidebar-search", to: "false")
        #expect(sidebar.visibilities.last == SidebarSearchVisibility(isShown: false))
        try settings().reset("general.sidebar-search")
        #expect(sidebar.visibilities.last == SidebarSearchVisibility(isShown: true))
    }

    // Catches: a field summoned with the setting off that stays on screen, or keeps filtering, after Escape
    @Test func escapeHidesASummonedFieldAndDropsItsFilter() {
        let model = WorkspaceModel()
        model.showsSidebarSearchSetting = false
        model.isSidebarSearchSummoned = true
        model.sidebarSearch = SidebarSearch("kel")

        model.leaveSidebarSearch()

        #expect(!model.isSidebarSearchShown)
        #expect(model.activeSidebarSearch == nil)
    }

    @Test func escapeKeepsAFieldThatTheSettingShows() {
        let model = WorkspaceModel()

        model.leaveSidebarSearch()

        #expect(model.isSidebarSearchShown)
    }
}
