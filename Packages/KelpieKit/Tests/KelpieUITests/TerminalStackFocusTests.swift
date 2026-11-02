import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// Arrow keys in the sidebar select spaces, so the terminal of the new space must not take the keys.
@MainActor
struct TerminalStackFocusTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
    private let stack = TerminalStack(model: WorkspaceModel())
    private let sidebar = NSTextView()
    private let terminal = NSTextView()

    init() {
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        content.addSubview(sidebar)
        stack.frame = content.bounds
        content.addSubview(stack)
        window.contentView = content
        stack.add(terminal)
        window.makeFirstResponder(sidebar)
    }

    private func layout() throws -> PaneLayout {
        var layout = PaneLayout()
        try layout.open(TerminalID(rawValue: 1)) { PaneID(rawValue: 1) }
        return layout
    }

    @Test func aSpaceChangeFromTheSidebarLeavesTheKeysInTheSidebar() throws {
        try stack.show(layout(), views: [TerminalID(rawValue: 1): terminal], takesFocus: false)

        #expect(window.firstResponder === sidebar)
    }

    @Test func aNewTerminalTakesTheKeys() throws {
        try stack.show(layout(), views: [TerminalID(rawValue: 1): terminal], takesFocus: true)

        #expect(window.firstResponder === terminal)
    }

    /// A file tab is a scroll view, which refuses the keys, so they must reach the text inside it.
    @Test func aScrollingTabGivesTheKeysToItsContent() throws {
        let scroll = NSScrollView()
        let text = NSTextView()
        scroll.documentView = text
        stack.add(scroll)

        try stack.show(layout(), views: [TerminalID(rawValue: 1): scroll], takesFocus: true)

        #expect(window.firstResponder === text)
    }

    @Test func aLaterLayoutPassDoesNotTakeTheKeysBack() throws {
        try stack.show(layout(), views: [TerminalID(rawValue: 1): terminal], takesFocus: false)

        stack.layout()

        #expect(window.firstResponder === sidebar)
    }
}
