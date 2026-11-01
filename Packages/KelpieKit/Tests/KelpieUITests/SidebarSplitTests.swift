import AppKit
@testable import KelpieUI
import Testing

/// The width lives in SwiftUI and AppKit together, so these run against a real split view.
@MainActor
final class SidebarSplitTests {
    private let model = WorkspaceModel()
    private var windows: [NSWindow] = []

    private func open(saved: Double?) throws -> SidebarSplit {
        model.sidebarWidth = saved
        let window = WindowChrome.window(hosting: MainView(model: model, stack: TerminalStack(model: model)), toolbar: WindowToolbar())
        window.setContentSize(NSSize(width: 1100, height: 720))
        windows.append(window)
        return try #require(SidebarSplit(in: window, model: model))
    }

    @Test func aFirstLaunchOpensTheSidebarAtTheStandardWidth() throws {
        let sidebar = try open(saved: nil)

        #expect(sidebar.width == 280)
    }

    @Test(arguments: [(320.0, 320.0), (600, 400), (90, 200)])
    func aSavedWidthComesBackWithinTheLimits(saved: Double, expected: Double) throws {
        let sidebar = try open(saved: saved)

        #expect(sidebar.width == expected)
    }

    /// The divider sits beside the floating sidebar, so a width kept in the wrong unit would shrink on every launch.
    @Test func aMovedDividerComesBackAtTheSameWidthOnTheNextLaunch() throws {
        let first = try open(saved: nil)
        first.split.setPosition(333, ofDividerAt: 0)
        let moved = first.width

        let second = try open(saved: model.sidebarWidth)

        #expect(moved != 280)
        #expect(second.width == moved)
    }

    @Test func aDragPastTheMaximumStopsThere() throws {
        let sidebar = try open(saved: nil)

        sidebar.split.setPosition(700, ofDividerAt: 0)

        #expect(sidebar.width == 400)
    }
}
