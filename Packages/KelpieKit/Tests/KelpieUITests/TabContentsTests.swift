import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// Every tab kind goes through one registry, so a kind that ends twice or leaves a view behind breaks every pane it was in.
@MainActor
struct TabContentsTests {
    private final class PlainContent: TabContent {
        let view = NSView()
        var ends = 0
        let title: String

        init(title: String) {
            self.title = title
        }

        var focusTarget: NSView {
            view
        }

        var look: TabLook {
            TabLook(title: title)
        }

        func text() throws(TerminalError) -> String {
            title
        }

        func end() {
            ends += 1
        }
    }

    private let one = TabID(rawValue: 1)
    private let two = TabID(rawValue: 2)

    @Test func eachTabHandsTheStackItsOwnView() {
        let tabs = TabContents()
        let first = PlainContent(title: "a")
        let second = PlainContent(title: "b")
        tabs.add(first, as: one)
        tabs.add(second, as: two)

        let views = tabs.views(of: [one, two, TabID(rawValue: 3)])

        #expect(views.count == 2)
        #expect(views[one] === first.view)
        #expect(views[two] === second.view)
    }

    @Test func endingATabEndsItsContentOnceAndForgetsIt() {
        let tabs = TabContents()
        let content = PlainContent(title: "a")
        let stack = NSView()
        stack.addSubview(content.view)
        tabs.add(content, as: one)

        tabs.end(one)
        tabs.end(one)

        #expect(content.ends == 1)
        #expect(content.view.superview == nil)
        #expect(tabs.look(of: one) == nil)
        #expect(tabs.views(of: [one]).isEmpty)
    }

    @Test func theLookAndTextComeFromTheContent() throws {
        let tabs = TabContents()
        tabs.add(PlainContent(title: "notes.md"), as: one)

        #expect(tabs.look(of: one)?.title == "notes.md")
        #expect(try tabs.text(of: one) == "notes.md")
        #expect(throws: TerminalError.self) { try tabs.text(of: two) }
    }
}
