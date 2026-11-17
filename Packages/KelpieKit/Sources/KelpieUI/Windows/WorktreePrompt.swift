import AppKit
import KelpieCore

@MainActor
enum WorktreePrompt {
    typealias LookUp = @MainActor (String) async -> Result<JiraIssueBranch, CommandError>

    static func ask(in window: NSWindow, project: String, lookUp: @escaping LookUp) async -> String? {
        let alert = NSAlert()
        alert.messageText = "New Worktree in \(project)"
        alert.informativeText = "Kelpie creates the branch at the commit of main in a new folder. The folder is the name in lowercase. "
            + "Paste a Jira link or key to name it after the issue."
        let field = nameField()
        let note = NSTextField(wrappingLabelWithString: "")
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 280
        let label = NSTextField(labelWithString: "Name or issue")
        field.setAccessibilityLabel(label.stringValue)
        let stack = NSStackView(views: [label, field, note])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.frame = NSRect(x: 0, y: 0, width: 280, height: 86)
        field.widthAnchor.constraint(equalToConstant: 280).isActive = true
        alert.accessoryView = stack
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        let paste = WorktreeIssuePaste(field: field, note: note, create: alert.buttons[0], lookUp: lookUp)
        field.delegate = paste
        let response = await alert.beginSheetModal(for: window)
        paste.cancel()
        guard response == .alertFirstButtonReturn else { return nil }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    static func nameField() -> NSTextField {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "ACME-12345/short-description"
        field.formatter = WorktreeNameFormatter()
        return field
    }
}

/// Looks up a pasted Jira link or key and puts the branch of the issue in the field.
@MainActor
final class WorktreeIssuePaste: NSObject, NSTextFieldDelegate {
    private let field: NSTextField
    private let note: NSTextField
    private let create: NSButton
    private let lookUp: WorktreePrompt.LookUp
    private var shown: String
    private var generation = 0
    private var task: Task<Void, Never>?

    init(field: NSTextField, note: NSTextField, create: NSButton, lookUp: @escaping WorktreePrompt.LookUp) {
        self.field = field
        self.note = note
        self.create = create
        self.lookUp = lookUp
        shown = field.stringValue
    }

    func controlTextDidChange(_: Notification) {
        let text = field.stringValue
        let inserted = text.count - shown.count
        shown = text
        cancel()
        note.stringValue = ""
        let input = JiraIssueInput.classify(text)
        create.isEnabled = !input.isLink
        guard input.isLink || inserted > 1, input != .name else { return }
        note.stringValue = "Looking up the issue…"
        let started = generation
        let lookUp = lookUp
        task = Task { [weak self] in
            let result = await lookUp(text)
            self?.show(result, generation: started)
        }
    }

    func cancel() {
        generation += 1
        task?.cancel()
        task = nil
    }

    private func show(_ result: Result<JiraIssueBranch, CommandError>, generation started: Int) {
        guard started == generation else { return }
        task = nil
        switch result {
        case let .success(found):
            field.stringValue = found.branch
            shown = found.branch
            note.stringValue = found.summary ?? found.note ?? ""
            create.isEnabled = true
        case let .failure(.invalidArguments(reason)):
            note.stringValue = reason
        case .failure(.unknown):
            note.stringValue = "The issue could not be looked up."
        }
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
        guard !JiraIssueInput.classify(partial as String).isLink else { return true }
        let kept = WorktreeName.typeable(partial as String)
        guard kept.utf16.count != partial.length else { return true }
        let caret = proposedSelRangePtr.map { WorktreeName.typeable(partial.substring(to: $0.pointee.location)).utf16.count }
        partialStringPtr.pointee = kept as NSString
        proposedSelRangePtr?.pointee = NSRange(location: caret ?? kept.utf16.count, length: 0)
        return false
    }
}
