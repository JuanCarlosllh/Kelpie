import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieTerminal
@testable import KelpieUI
import Testing

@MainActor
final class ShownUsage: ClaudeUsageConfiguring {
    private(set) var visibilities: [ClaudeUsageVisibility] = []

    func apply(_ visibility: ClaudeUsageVisibility) {
        visibilities.append(visibility)
    }
}

@MainActor
struct ClaudeUsageSettingsTests {
    private let file: SettingsFile
    private let terminals: GhosttyTerminals
    private let usage = ShownUsage()

    init() throws {
        let folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        file = SettingsFile(url: folder.appendingPathComponent("Kelpie/settings.json"))
        terminals = GhosttyTerminals(environment: ["KELPIE_GHOSTTY_USER_CONFIG": "off"], settings: file.ghosttyURL, values: file.load())
    }

    private func model() -> SettingsModel {
        SettingsModel(
            values: file.load(), store: file, terminal: terminals, files: ShownFileList(), reviews: ShownReviews(), editors: ShownEditors(),
            readers: ShownReaders(), icons: ShownIcons(), secrets: KeptSecrets(), jira: ShownJira(), usage: usage,
        )
    }

    @Test func theToggleReachesTheWindowAndResetsToShown() throws {
        try model().set("general.claude-usage", to: "false")
        #expect(usage.visibilities.last == ClaudeUsageVisibility(isShown: false))
        try model().reset("general.claude-usage")
        #expect(usage.visibilities.last == ClaudeUsageVisibility(isShown: true))
    }
}
