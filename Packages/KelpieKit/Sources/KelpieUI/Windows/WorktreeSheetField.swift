import AppKit

/// A field of the New Worktree sheet, whose field editor would otherwise keep Return and Escape from the sheet's buttons.
@MainActor
protocol WorktreeSheetField {
    var onSubmit: () -> Void { get }
    var onCancel: () -> Void { get }
}

extension WorktreeSheetField {
    /// False for any other command, and for Return when `submits` is false, so the field editor handles it.
    func handleKey(_ selector: Selector, submits: Bool = true) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)) where submits: onSubmit()
        case #selector(NSResponder.cancelOperation(_:)): onCancel()
        default: return false
        }
        return true
    }
}
