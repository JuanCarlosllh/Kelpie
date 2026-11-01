import AppKit

@MainActor
enum WorktreePrompt {
    static func ask(in window: NSWindow, project: String) async -> String? {
        let alert = NSAlert()
        alert.messageText = "New Worktree in \(project)"
        alert.informativeText = "Kelpie creates the branch at the commit of main in a new folder. The folder is the name in lowercase."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "ACME-12345/short-description"
        alert.accessoryView = field
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return nil }
        let name = field.stringValue.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }
}
