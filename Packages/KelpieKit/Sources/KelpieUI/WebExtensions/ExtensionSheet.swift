import AppKit

/// The consent an install needs: Kelpie grants everything the extension asks for, as Chrome does, so the sheet says what that is.
@MainActor
enum ExtensionSheet {
    static func alert(for review: ExtensionReview) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Install “\(review.name)”?"
        alert.informativeText = text(for: review)
        alert.addButton(withTitle: "Install")
        alert.addButton(withTitle: "Cancel")
        return alert
    }

    static func confirm(_ review: ExtensionReview, in window: NSWindow) async -> Bool {
        await alert(for: review).beginSheetModal(for: window) == .alertFirstButtonReturn
    }

    static func text(for review: ExtensionReview) -> String {
        let sections = [
            ("It gets these permissions", review.permissions),
            ("It can read and change these sites, localhost included", review.sites),
            ("Kelpie does not support", review.unsupported),
            ("WebKit warns", review.warnings),
        ]
        let lines = sections.filter { !$0.1.isEmpty }.map { title, items in "\(title):\n" + items.map { "• \($0)" }.joined(separator: "\n") }
        return ([review.version.isEmpty ? "" : "Version \(review.version)."] + lines).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}
