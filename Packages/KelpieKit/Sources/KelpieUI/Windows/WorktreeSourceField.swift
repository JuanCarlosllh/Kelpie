import AppKit
import KelpieCore
import SwiftUI

/// An AppKit field, because a SwiftUI one moves the caret to the end whenever the filter drops a character.
struct WorktreeSourceField: NSViewRepresentable {
    let text: String
    let prompt: String
    let label: String
    let onEdit: (String) -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void
    var accepting: (String) -> String = WorktreeForm.accepted
    var takesFocus = true
    var issueList: IssueSuggestionList?
    var branchList: BranchSuggestionList?

    static func makeField(accepting: @escaping (String) -> String = WorktreeForm.accepted, takesFocus: Bool = true) -> NSTextField {
        let field = takesFocus ? FocusedTextField() : NSTextField()
        field.formatter = WorktreeNameFormatter(accepting: accepting)
        return field
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = Self.makeField(accepting: accepting, takesFocus: takesFocus)
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        field.placeholderString = prompt
        field.setAccessibilityLabel(label)
        field.isEnabled = context.environment.isEnabled
        if let issueList, !issueList.suggestions.isEmpty {
            context.coordinator.suggestions.show(issueList, below: field)
        } else {
            context.coordinator.suggestions.hide()
        }
        if let branchList, !branchList.branches.isEmpty {
            context.coordinator.branches.show(branchList, below: field)
        } else {
            context.coordinator.branches.hide()
        }
    }

    static func dismantleNSView(_: NSTextField, coordinator: Coordinator) {
        coordinator.suggestions.hide()
        coordinator.branches.hide()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: WorktreeSourceField
        let suggestions = IssueSuggestionPanel()
        let branches = BranchSuggestionPanel()

        init(parent: WorktreeSourceField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.onEdit(field.stringValue)
        }

        /// The field editor would otherwise take Return and Escape before the sheet's buttons see them.
        func control(_: NSControl, textView _: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveUp(_:)): return (parent.issueList?.onMove ?? parent.branchList?.onMove)?(-1) ?? false
            case #selector(NSResponder.moveDown(_:)): return (parent.issueList?.onMove ?? parent.branchList?.onMove)?(1) ?? false
            case #selector(NSResponder.insertNewline(_:)): parent.onSubmit()
            case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
            default: return false
            }
            return true
        }
    }
}

private final class FocusedTextField: NSTextField {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, window.firstResponder === window else { return }
            window.makeFirstResponder(self)
        }
    }
}

final class WorktreeNameFormatter: Formatter {
    private let accepting: (String) -> String

    init(accepting: @escaping (String) -> String) {
        self.accepting = accepting
        super.init()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("not decoded from a nib")
    }

    override func string(for obj: Any?) -> String? {
        obj as? String
    }

    override func getObjectValue(
        _ obj: AutoreleasingUnsafeMutablePointer<AnyObject?>?,
        for string: String,
        errorDescription _: AutoreleasingUnsafeMutablePointer<NSString?>?,
    ) -> Bool {
        obj?.pointee = string as NSString
        return true
    }

    override func isPartialStringValid(
        _ partialStringPtr: AutoreleasingUnsafeMutablePointer<NSString>,
        proposedSelectedRange proposedSelRangePtr: NSRangePointer?,
        originalString _: String,
        originalSelectedRange _: NSRange,
        errorDescription _: AutoreleasingUnsafeMutablePointer<NSString?>?,
    ) -> Bool {
        let partial = partialStringPtr.pointee
        let kept = accepting(partial as String)
        guard kept.utf16.count != partial.length else { return true }
        let caret = proposedSelRangePtr.map { WorktreeName.typeable(partial.substring(to: $0.pointee.location)).utf16.count }
        partialStringPtr.pointee = kept as NSString
        proposedSelRangePtr?.pointee = NSRange(location: caret ?? kept.utf16.count, length: 0)
        return false
    }
}
