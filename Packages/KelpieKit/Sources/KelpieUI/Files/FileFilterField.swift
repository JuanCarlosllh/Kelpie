import AppKit
import SwiftUI

/// The system search field, as Xcode's navigator filter uses. Down or Return moves to the list, and Escape clears it, then leaves.
struct FileFilterField: NSViewRepresentable {
    let text: String
    var placeholder = "Filter"
    /// A change takes the keys into the field, as ⌘F does for the Control Panel's filter.
    var focusRequest = 0
    let onChange: (String) -> Void
    let onDown: () -> Void
    let onLeave: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = placeholder
        field.sendsSearchStringImmediately = true
        field.delegate = context.coordinator
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.field = self
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.focusRequest != focusRequest {
            context.coordinator.focusRequest = focusRequest
            field.window?.makeFirstResponder(field)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var field: FileFilterField
        var focusRequest: Int

        init(_ field: FileFilterField) {
            self.field = field
            focusRequest = field.focusRequest
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let search = notification.object as? NSSearchField else { return }
            field.onChange(search.stringValue)
        }

        func control(_ control: NSControl, textView _: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.insertNewline(_:)):
                field.onDown()
            case #selector(NSResponder.cancelOperation(_:)) where !control.stringValue.isEmpty:
                control.stringValue = ""
                field.onChange("")
            case #selector(NSResponder.cancelOperation(_:)):
                field.onLeave()
            default:
                return false
            }
            return true
        }
    }
}
