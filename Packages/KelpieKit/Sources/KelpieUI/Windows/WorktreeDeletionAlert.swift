import AppKit
import KelpieCore

struct WorktreeDeletionText: Equatable {
    let name: String
    let message: String
    let details: [String]
    let defaultsToCancel: Bool

    init(_ deletion: WorktreeDeletion, terminals: Int, running: [CloseRisk] = []) {
        name = deletion.path.split(separator: "/").last.map(String.init) ?? deletion.path
        message = "Delete the worktree “\(name)”?"
        defaultsToCancel = deletion.isLocked || deletion.losesWork(deleting: deletion.branches)
        var details = [Self.deleted(deletion)]
        if deletion.isLocked {
            details.append("Git has locked this worktree. Kelpie unlocks it before it deletes it.")
        }
        let unmerged = deletion.branches.filter { !$0.isMerged }.map(\.name)
        if !unmerged.isEmpty {
            let (verb, owner) = unmerged.count == 1 ? ("is", "Its") : ("are", "Their")
            details.append("\(unmerged.joined(separator: ", ")) \(verb) not merged into \(deletion.mainBranch). \(owner) commits will be lost.")
        }
        if deletion.hasDetachedWork {
            details.append("Its detached HEAD holds commits that are not in \(deletion.mainBranch). They will be lost.")
        }
        if deletion.isDirty {
            details.append("The folder has uncommitted changes. They will be lost.")
        }
        if terminals > 0 {
            details.append(terminals == 1 ? "Its terminal will close." : "Its \(terminals) terminals will close.")
        }
        if let stopping = Self.stopping(running, terminals: terminals) {
            details.append(stopping)
        }
        self.details = details
    }

    /// Each worktree keeps its own paragraph, so every warning sits under the worktree it belongs to.
    init(many texts: [WorktreeDeletionText]) {
        name = "\(texts.count) worktrees"
        message = "Delete \(texts.count) worktrees?"
        details = texts.map { ([$0.name] + $0.details).joined(separator: "\n") }
        defaultsToCancel = texts.contains(where: \.defaultsToCancel)
    }

    private static func stopping(_ running: [CloseRisk], terminals: Int) -> String? {
        let names = running.map(CloseText.name(of:)).reduce(into: [String]()) { names, name in
            if !names.contains(name) { names.append(name) }
        }
        let place = terminals == 1 ? "its terminal" : "its terminals"
        switch names.count {
        case 0: return nil
        case 1: return "\(names[0]) runs in \(place). It will stop."
        default: return "\(CloseText.joined(names)) run in \(place). They will stop."
        }
    }

    private static func deleted(_ deletion: WorktreeDeletion) -> String {
        guard deletion.isListed else { return "Git no longer lists this worktree, so Kelpie only closes its terminals." }
        let names = deletion.branches.map(\.name)
        switch names.count {
        case 0: return "Kelpie deletes its folder. No branches are deleted."
        case 1: return "Kelpie deletes its folder and 1 branch: \(names[0])."
        default: return "Kelpie deletes its folder and \(names.count) branches: \(names.joined(separator: ", "))."
        }
    }
}

@MainActor
enum WorktreeDeletionAlert {
    /// A sheet that warns of lost work gives Return to Cancel, so a reflex keypress never deletes it.
    static func confirm(_ text: WorktreeDeletionText, in window: NSWindow) async -> Bool {
        await confirm(text, companions: [], in: window) != nil
    }

    /// Answers the indexes of the companions whose boxes the user checked, or nil for Cancel.
    static func confirm(_ text: WorktreeDeletionText, companions: [WorktreeDeletionText], in window: NSWindow) async -> [Int]? {
        let alert = alert(for: text)
        let boxes = companions.map { NSButton(checkboxWithTitle: "Also delete the companion “\($0.name)”", target: nil, action: nil) }
        if !companions.isEmpty { alert.accessoryView = accessory(boxes, companions) }
        guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return nil }
        return boxes.indices.filter { boxes[$0].state == .on }
    }

    private static func accessory(_ boxes: [NSButton], _ companions: [WorktreeDeletionText]) -> NSView {
        let rows = zip(boxes, companions).flatMap { box, companion -> [NSView] in
            let details = NSTextField(wrappingLabelWithString: companion.details.joined(separator: " "))
            details.font = .preferredFont(forTextStyle: .footnote)
            details.textColor = .secondaryLabelColor
            details.preferredMaxLayoutWidth = 280
            return [box, details]
        }
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.frame.size = NSSize(width: 300, height: stack.fittingSize.height)
        return stack
    }

    private static func alert(for text: WorktreeDeletionText) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = text.message
        alert.informativeText = text.details.joined(separator: "\n\n")
        alert.alertStyle = text.defaultsToCancel ? .critical : .warning
        let delete = alert.addButton(withTitle: "Delete")
        delete.hasDestructiveAction = true
        let cancel = alert.addButton(withTitle: "Cancel")
        if text.defaultsToCancel {
            delete.keyEquivalent = ""
            cancel.keyEquivalent = "\r"
        }
        return alert
    }

    static func report(_ failures: [String], in window: NSWindow) {
        let alert = NSAlert()
        alert.messageText = failures.count == 1 ? "1 worktree was not deleted" : "\(failures.count) worktrees were not deleted"
        alert.informativeText = failures.joined(separator: "\n\n")
        alert.beginSheetModal(for: window)
    }
}
