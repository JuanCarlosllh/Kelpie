import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// A reply's row in a window that is never shown, hovered with the events AppKit sends.
@MainActor
struct ReplyRowViewTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)

    private func row(copied: String?, date: Date?) -> ReplyRowView {
        window.isReleasedWhenClosed = false
        let layout = ReplyLayout([.text(NSAttributedString(string: "A reply.", attributes: [.font: ReplyStyle.body]))], width: 500)
        let row = ReplyRowView()
        row.frame = NSRect(x: 0, y: 40, width: 500, height: max(layout.height, 30))
        row.show(layout, id: "r1", copied: copied, date: date)
        window.contentView?.addSubview(row)
        return row
    }

    private func event(_ type: NSEvent.EventType) throws -> NSEvent {
        try #require(NSEvent.enterExitEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, trackingNumber: 0, userData: nil,
        ))
    }

    private func bar(of row: ReplyRowView) -> HoverBar? {
        row.subviews.compactMap { $0 as? HoverBar }.first
    }

    @Test func hoveringAMessageShowsItsTimeAndACopyButtonUntilThePointerLeaves() throws {
        let row = row(copied: "A reply.", date: Date(timeIntervalSince1970: 1_795_168_800))

        try row.mouseEntered(with: event(.mouseEntered))
        let bar = try #require(bar(of: row))
        #expect(bar.time?.isEmpty == false)
        #expect(bar.frame.maxX == row.bounds.maxX)
        #expect(row.bounds.contains(bar.frame))

        try row.mouseExited(with: event(.mouseExited))
        #expect(self.bar(of: row) == nil)
    }

    @Test func aRowWithNothingToCopyShowsNoBarAndOffersNoCopy() throws {
        let row = row(copied: nil, date: nil)

        try row.mouseEntered(with: event(.mouseEntered))

        #expect(bar(of: row) == nil)
        #expect(row.accessibilityCustomActions()?.isEmpty ?? true)
    }

    @Test func copyIsAnActionVoiceOverOffers() {
        let row = row(copied: "A reply.", date: nil)

        #expect(row.isAccessibilityElement())
        #expect(row.accessibilityCustomActions()?.map(\.name) == ["Copy"])
    }
}
