import AppKit
import SwiftUI

/// The sparse folders, a native token field whose completions are the form's folder suggestions.
struct WorktreeFolderField: NSViewRepresentable {
    let folders: [String]
    /// True while the folder the user types into is still read from git.
    let isListing: Bool
    let suggest: (String) -> [String]
    let onType: (String) -> Void
    let onEdit: ([String]) -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> NSTokenField {
        let field = NSTokenField()
        field.tokenizingCharacterSet = CharacterSet(charactersIn: "\n")
        field.completionDelay = 0
        field.placeholderString = "src/app"
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Folders")
        return field
    }

    func updateNSView(_ field: NSTokenField, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if field.currentEditor() == nil, field.objectValue as? [String] != folders { field.objectValue = folders }
        if coordinator.wasListing, !isListing, let editor = field.currentEditor() as? NSTextView, !Coordinator.typing(in: editor).isEmpty {
            editor.complete(nil)
        }
        coordinator.wasListing = isListing
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, NSTokenFieldDelegate {
        var parent: WorktreeFolderField
        var wasListing = false

        init(parent: WorktreeFolderField) {
            self.parent = parent
        }

        /// Tokens show as attachment characters, so the text after the last one is the folder being typed.
        static func typing(in editor: NSTextView) -> String {
            editor.string.split(separator: "\u{FFFC}", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        }

        func tokenField(
            _: NSTokenField,
            completionsForSubstring substring: String,
            indexOfToken _: Int,
            indexOfSelectedItem _: UnsafeMutablePointer<Int>?,
        ) -> [Any]? {
            parent.onType(substring)
            return parent.suggest(substring)
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTokenField else { return }
            let typing = (field.currentEditor() as? NSTextView).map(Self.typing) ?? ""
            var tokens = (field.objectValue as? [Any] ?? []).compactMap { $0 as? String }
            if !typing.isEmpty, tokens.last == typing { tokens.removeLast() }
            parent.onType(typing)
            parent.onEdit(tokens)
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTokenField else { return }
            parent.onEdit((field.objectValue as? [Any] ?? []).compactMap { $0 as? String })
        }

        /// Return turns typed text into a token first, and creates only once nothing is left to turn.
        func control(_: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)) where Self.typing(in: textView).isEmpty: parent.onSubmit()
            case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
            default: return false
            }
            return true
        }
    }
}
