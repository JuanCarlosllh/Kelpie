import AppKit
@testable import KelpieUI
import Testing

/// The filter field must hand the keys on as Xcode's navigator filter does, and Escape must never leave a stale filter behind.
@MainActor
struct FileFilterFieldTests {
    private final class Calls {
        var changes: [String] = []
        var downs = 0
        var leaves = 0
    }

    private func coordinator(text: String, calls: Calls) -> (FileFilterField.Coordinator, NSSearchField) {
        let field = FileFilterField(text: text, onChange: { calls.changes.append($0) }, onDown: { calls.downs += 1 }, onLeave: { calls.leaves += 1 })
        let search = NSSearchField()
        search.stringValue = text
        return (FileFilterField.Coordinator(field), search)
    }

    @Test func downAndReturnMoveToTheList() {
        let calls = Calls()
        let (coordinator, field) = coordinator(text: "asd", calls: calls)

        #expect(coordinator.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.moveDown(_:))))
        #expect(coordinator.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:))))
        #expect(calls.downs == 2)
    }

    @Test func escapeClearsTheFilterAndASecondEscapeLeaves() {
        let calls = Calls()
        let (coordinator, field) = coordinator(text: "asd", calls: calls)

        #expect(coordinator.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        #expect(field.stringValue == "")
        #expect(calls.changes == [""])
        #expect(calls.leaves == 0)

        #expect(coordinator.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.cancelOperation(_:))))
        #expect(calls.leaves == 1)
    }

    @Test func otherKeysKeepTheirUsualMeaning() {
        let (coordinator, field) = coordinator(text: "asd", calls: Calls())

        #expect(!coordinator.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.moveLeft(_:))))
    }
}
