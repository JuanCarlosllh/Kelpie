import AppKit
import KelpieCore
@testable import KelpieUI
import SwiftUI
import Testing

/// A tab that shows its conversation keeps its pane, its strip and its neighbours, as `docs/adr/0008` decides.
@MainActor
struct TerminalStackConversationTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
    private let model = WorkspaceModel()
    private let stack: TerminalStack
    private let sidebar = NSTextView()
    private let left = NSTextView()
    private let right = NSTextView()
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)
    private let session = ConversationSession(owner: .terminal(TerminalID(rawValue: 1)))

    init() {
        stack = TerminalStack(model: model)
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
        content.addSubview(sidebar)
        stack.frame = content.bounds
        content.addSubview(stack)
        window.contentView = content
        stack.add(left)
        stack.add(right)
        model.conversations[one] = session
        window.makeFirstResponder(sidebar)
    }

    /// The left pane holds terminal 1 and has the focus, the right pane holds terminal 2.
    private func layout() throws -> PaneLayout {
        var layout = PaneLayout()
        var next = 0
        try layout.open(one) {
            next += 1
            return PaneID(rawValue: next)
        }
        try layout.split(nil, side: .right, with: two) {
            next += 1
            return PaneID(rawValue: next)
        }
        try layout.select(one)
        return layout
    }

    private func show(conversations: [TabID: ConversationSession], takesFocus: Bool = false, covers: Bool = false) throws {
        try stack.show(
            layout(), views: [one: left, two: right], takesFocus: takesFocus, covers: covers, strips: !covers, conversations: conversations,
        )
    }

    private var shownConversations: [NSView] {
        stack.subviews.filter { $0 is NSHostingView<ConversationView> && !$0.isHidden }
    }

    private var strips: Int {
        stack.subviews.count { $0 is NSHostingView<PaneTabs> }
    }

    @Test func aTabOnItsConversationHidesOnlyItsOwnTerminalAndKeepsItsStrip() throws {
        try show(conversations: [one: session])

        let layout = try layout()
        let pane = try #require(layout.pane(of: one))
        #expect(left.isHidden)
        #expect(!right.isHidden)
        #expect(shownConversations.map(\.frame) == [stack.frame(for: pane.id, in: layout)])
        #expect(strips == 2)
    }

    @Test func theHiddenTerminalNeverTakesTheKeysAndTheConversationAsksForThem() throws {
        try show(conversations: [one: session], takesFocus: true)

        #expect(window.firstResponder !== left)
        #expect(session.focusRequest == 1)
    }

    @Test func backOnItsTerminalTheTabShowsItsSurfaceAgain() throws {
        try show(conversations: [one: session], takesFocus: true)

        try show(conversations: [:], takesFocus: true)

        #expect(!left.isHidden)
        #expect(window.firstResponder === left)
        #expect(shownConversations.isEmpty)
    }

    @Test func theOrchestratorsCoverStillHidesEveryPaneAndItsStrips() throws {
        try show(conversations: [:], covers: true)

        #expect(left.isHidden && right.isHidden)
        #expect(strips == 0)
        #expect(shownConversations.count == 1)
    }
}
