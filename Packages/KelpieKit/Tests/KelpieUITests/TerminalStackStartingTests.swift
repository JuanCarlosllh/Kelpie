import AppKit
import KelpieCore
@testable import KelpieUI
import SwiftUI
import Testing

/// A pane whose tab has no view yet, or whose terminal has shown no text, shows a spinner instead of an empty pane.
@MainActor
struct TerminalStackStartingTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
    private let stack = TerminalStack(model: WorkspaceModel(), slideDuration: 0)
    private let left = NSView()
    private let right = NSView()
    private let worker = NSView()
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)
    private let three = TerminalID(rawValue: 3)

    init() {
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
        window.contentView = content
        stack.frame = content.bounds
        content.addSubview(stack)
        stack.add(left)
        stack.add(right)
        stack.add(worker)
    }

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
        return layout
    }

    private var spinners: [NSView] {
        stack.subviews.filter { $0 is NSHostingView<TerminalStarting> }
    }

    @Test func aBlankTerminalShowsASpinnerOverItsOwnPaneAboveItsSurface() throws {
        try stack.show(layout(), views: [one: left, two: right], takesFocus: false, starting: [one])

        #expect(spinners.map(\.frame) == [left.frame])
        let spinner = try #require(spinners.first)
        #expect(try #require(stack.subviews.firstIndex(of: spinner)) > #require(stack.subviews.firstIndex(of: left)))
    }

    @Test func clicksOnTheSpinnerReachTheTerminalUnderIt() throws {
        try stack.show(layout(), views: [one: left, two: right], takesFocus: false, starting: [one])

        let spinner = try #require(spinners.first)
        #expect(spinner.hitTest(CGPoint(x: spinner.frame.midX, y: spinner.frame.midY)) == nil)
    }

    @Test func aTabWhoseTerminalIsNotOpenYetShowsASpinnerInsteadOfAnEmptyPane() throws {
        try stack.show(layout(), views: [two: right], takesFocus: false)

        let pane = try #require(layout().pane(of: one))
        #expect(try spinners.map(\.frame) == [stack.frame(for: pane.id, in: layout())])
    }

    @Test func theSpinnerGoesOnceTheTerminalShowsText() throws {
        try stack.show(layout(), views: [one: left, two: right], takesFocus: false, starting: [one])

        try stack.show(layout(), views: [one: left, two: right], takesFocus: false)

        #expect(spinners.isEmpty)
    }

    @Test func aTabOnItsConversationShowsNoSpinner() throws {
        let session = ConversationSession(owner: .terminal(one))
        try stack.show(layout(), views: [one: left, two: right], takesFocus: false, conversations: [one: session], starting: [one])

        #expect(spinners.isEmpty)
    }

    @Test func aBlankPreviewedWorkerShowsTheSpinnerOverItsTerminalInTheColumn() throws {
        let guest = TerminalStack.Guest(surface: worker, terminal: three)
        let column = TerminalStack.Column(placement: .left, width: 300, preview: guest)

        try stack.show(layout(), views: [one: left, two: right], takesFocus: false, column: column, starting: [three])

        #expect(spinners.map(\.frame) == [worker.frame])
    }
}
