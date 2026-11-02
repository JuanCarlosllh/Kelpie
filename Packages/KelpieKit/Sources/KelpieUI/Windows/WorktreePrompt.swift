import AppKit
import KelpieCore

@MainActor
enum WorktreePrompt {
    static func ask(in window: NSWindow, project: String) async -> String? {
        let alert = NSAlert()
        alert.messageText = "New Worktree in \(project)"
        alert.informativeText = "Kelpie creates the branch at the commit of main in a new folder. The folder is the name in lowercase."
        let field = nameField()
        alert.accessoryView = field
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return nil }
        let name = field.stringValue.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    static func nameField() -> NSTextField {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "ACME-12345/short-description"
        field.formatter = WorktreeNameFormatter()
        return field
    }
}

final class WorktreeNameFormatter: Formatter {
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
        let kept = WorktreeName.typeable(partial as String)
        guard kept.utf16.count != partial.length else { return true }
        let caret = proposedSelRangePtr.map { WorktreeName.typeable(partial.substring(to: $0.pointee.location)).utf16.count }
        partialStringPtr.pointee = kept as NSString
        proposedSelRangePtr?.pointee = NSRange(location: caret ?? kept.utf16.count, length: 0)
        return false
    }
}
