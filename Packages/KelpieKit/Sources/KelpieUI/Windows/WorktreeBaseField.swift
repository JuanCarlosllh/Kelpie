import AppKit
import SwiftUI

/// Start from, a native combo box whose list is the form's ranked branch suggestions.
struct WorktreeBaseField: NSViewRepresentable {
    let text: String
    let suggestions: [String]
    let onEdit: (String) -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> NSComboBox {
        let box = NSComboBox()
        box.usesDataSource = false
        box.completes = false
        box.numberOfVisibleItems = 12
        box.delegate = context.coordinator
        box.setAccessibilityLabel("Start from")
        return box
    }

    func updateNSView(_ box: NSComboBox, context: Context) {
        context.coordinator.parent = self
        box.isEnabled = context.environment.isEnabled
        if box.stringValue != text { box.stringValue = text }
        if box.objectValues as? [String] != suggestions {
            box.removeAllItems()
            box.addItems(withObjectValues: suggestions)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, NSComboBoxDelegate {
        var parent: WorktreeBaseField

        init(parent: WorktreeBaseField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let box = notification.object as? NSComboBox else { return }
            parent.onEdit(box.stringValue)
        }

        /// The box changes its text only after this, so the picked item is read from the selection.
        func comboBoxSelectionDidChange(_ notification: Notification) {
            guard let box = notification.object as? NSComboBox, let picked = box.objectValueOfSelectedItem as? String else { return }
            parent.onEdit(picked)
        }

        /// The open list takes Return and Escape itself, so these reach the sheet only while it is closed.
        func control(_: NSControl, textView _: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)): parent.onSubmit()
            case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
            default: return false
            }
            return true
        }
    }
}
