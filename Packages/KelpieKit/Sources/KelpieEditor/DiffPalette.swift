import AppKit

/// System colours with a light wash, so the rows follow light and dark mode and the code stays readable on them.
enum DiffPalette {
    static func background(_ kind: DiffRow.Kind) -> NSColor? {
        switch kind {
        case .added: NSColor.systemGreen.withAlphaComponent(0.15)
        case .removed: NSColor.systemRed.withAlphaComponent(0.15)
        case .header: NSColor.systemBlue.withAlphaComponent(0.08)
        case .file: NSColor.labelColor.withAlphaComponent(0.08)
        case .context, .note: nil
        }
    }
}
