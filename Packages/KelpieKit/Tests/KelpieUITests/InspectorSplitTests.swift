import AppKit
import KelpieCore
@testable import KelpieUI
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
        return try (window, #require(Self.inspector(in: content)))
    }

    private static func inspector(in view: NSView) -> NSSplitViewItem? {
        let items = ((view as? NSSplitView)?.delegate as? NSSplitViewController)?.splitViewItems ?? []
        return items.first { $0.behavior == .inspector } ?? view.subviews.lazy.compactMap(inspector(in:)).first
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

    @Test func everyInspectorIconExistsInSFSymbols() {
        for symbol in ["sidebar.right"] + InspectorSection.allCases.map(\.symbol) {
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol) renders blank")
        }
    }
}
