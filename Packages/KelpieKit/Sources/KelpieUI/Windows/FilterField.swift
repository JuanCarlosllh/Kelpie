import AppKit
import SwiftUI

/// The system search field, as Xcode's navigator filter uses. Down or Return moves to the list, and Escape clears it, then leaves.
struct FilterField: NSViewRepresentable {
    var placeholder = "Filter"
    let text: String
    let onChange: (String) -> Void
    let onDown: () -> Void
    let onLeave: () -> Void
    /// Each new value puts the keys in the field.
    var focusRequest = 0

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
        guard focusRequest != context.coordinator.focusRequest else { return }
        context.coordinator.focusRequest = focusRequest
        // A field made in this update has no window yet.
        DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var field: FilterField
        var focusRequest = 0

        init(_ field: FilterField) {
            self.field = field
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
