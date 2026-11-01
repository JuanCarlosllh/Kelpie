import AppKit
import KelpieCore
@testable import KelpieUI
import SwiftUI
import Testing

/// SwiftUI builds the inspector as a nested AppKit split, so these run against a real window.
@MainActor
final class InspectorSplitTests {
    private let model = WorkspaceModel()
    private lazy var stack = TerminalStack(model: model)
    private var windows: [NSWindow] = []

    private func open() throws -> (NSWindow, NSSplitViewItem) {
        let window = WindowChrome.window(hosting: MainView(model: model, stack: stack), toolbar: WindowToolbar())
        window.setContentSize(NSSize(width: 1100, height: 720))
        windows.append(window)
        let content = try #require(window.contentView)
        content.layoutSubtreeIfNeeded()
        return try (window, #require(Inspector.splitItem(in: content)))
    }

    @Test func aFirstLaunchShowsTheTerminalsWithoutTheInspector() throws {
        let (_, inspector) = try open()

        #expect(inspector.isCollapsed)
    }

    @Test func aShownInspectorOpensAtTheStandardWidth() throws {
        model.isInspectorPresented = true
        let (_, inspector) = try open()

        #expect(!inspector.isCollapsed)
        #expect(abs(inspector.viewController.view.frame.width - Inspector.standardWidth) < 0.5)
    }

    /// A Ghostty surface under a new superview draws blank.
    @Test func showingTheInspectorKeepsTheTerminalsInTheirView() throws {
        let (window, inspector) = try open()
        let host = try #require(stack.superview)

        model.isInspectorPresented = true
        RunLoop.main.run(until: .now + 0.05)
        window.contentView?.layoutSubtreeIfNeeded()

        #expect(!inspector.isCollapsed)
        #expect(stack.superview === host)
    }

    /// A window narrower than this pushes the sidebar out of view.
    @Test func theRoomRuleMatchesTheWidthTheOpenInspectorNeeds() throws {
        model.isInspectorPresented = true
        let (window, _) = try open()
        let sidebar = try #require(SidebarSplit(in: window, model: model))

        let needed = try #require(window.contentView).fittingSize.width

        #expect(abs(needed - InspectorRoom.width(sidebar: sidebar.columnWidth, inspector: Inspector.standardWidth)) < 0.5)
    }

    @Test func theSectionIconsSitAtTheTopOfThePanel() {
        let panel = NSHostingView(rootView: Inspector(model: model))
        panel.frame = NSRect(x: 0, y: 0, width: Inspector.standardWidth, height: 600)
        panel.layoutSubtreeIfNeeded()
        let icons = panel.subviews.map { $0.convert($0.bounds, to: panel) }

        #expect(icons.count == InspectorSection.allCases.count)
        #expect(icons.allSatisfy { panel.isFlipped && $0.maxY <= TerminalStack.stripHeight })
    }

    @Test func everyInspectorIconExistsInSFSymbols() {
        for symbol in ["sidebar.right"] + InspectorSection.allCases.map(\.symbol) {
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol) renders blank")
        }
    }
}
