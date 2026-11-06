import Foundation
import KelpieCore
import KelpieThemes
import Testing

/// Asks the real GitHub and Open VSX, so it runs only with `KELPIE_LIVE_THEMES=1`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["KELPIE_LIVE_THEMES"] == "1"))
struct ThemeDownloadsLiveTests {
    private let root = URL(fileURLWithPath: "/tmp/kelpie-live-themes-\(UUID().uuidString)")

    @Test func rosePineComesFromItsRepository() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let download = try await ThemeDownloads().download("https://github.com/rose-pine/vscode")

        #expect(download.origin == "repository")
        let result = try ThemeFolder(root: root).save(download)
        #expect(result.added.contains("rose-pine-moon"))
        #expect(result.skipped["Rosé Pine"] == "rose-pine is built into Kelpie")
    }

    @Test func catppuccinComesFromOpenVSX() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let download = try await ThemeDownloads().download("https://github.com/catppuccin/vscode/tree/main/packages/catppuccin-vsc")

        #expect(download.origin.hasPrefix("Open VSX "))
        let result = try ThemeFolder(root: root).save(download)
        #expect(result.added.contains("catppuccin-frappe"))
        #expect(ThemeFolder(root: root).colours(of: "catppuccin-frappe")?.terminal != nil)
    }
}
