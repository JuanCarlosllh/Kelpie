import AppKit
import KelpieCore

/// System colours with a light wash, so the rows follow light and dark mode and the code stays readable on them.
enum DiffPalette {
    static func background(_ kind: DiffRow.Kind) -> NSColor? {
        switch kind {
        case .added: NSColor.systemGreen.withAlphaComponent(0.15)
        case .removed: NSColor.systemRed.withAlphaComponent(0.15)
        case .header: NSColor.systemBlue.withAlphaComponent(0.08)
        case .filler: NSColor.labelColor.withAlphaComponent(0.04)
        case .context, .note, .file: nil
        }
    }

    /// The changed words of a paired line, stronger than the wash of their row.
    static func word(_ kind: DiffRow.Kind) -> NSColor? {
        switch kind {
        case .added: NSColor.systemGreen.withAlphaComponent(0.35)
        case .removed: NSColor.systemRed.withAlphaComponent(0.35)
        case .header, .context, .note, .file, .filler: nil
        }
    }

    /// A file's header: a band clearly apart from the code, edged by separators.
    static let header = NSColor.labelColor.withAlphaComponent(0.14)
    static let headerEdge = NSColor.separatorColor

    /// The status letter takes the colour the Source Control section gives it.
    static func status(_ status: ChangeStatus) -> NSColor {
        switch status {
        case .added, .untracked: .systemGreen
        case .deleted: .systemRed
        case .renamed: .systemPurple
        case .conflicted: .systemOrange
        case .modified: .systemBlue
        }
    }

    /// The band behind a file header, from the left edge of the gutter or the text to the right edge, and its edges.
    static func drawHeader(in band: NSRect, clippedTo rect: NSRect) {
        header.setFill()
        band.intersection(rect).fill(using: .sourceOver)
        headerEdge.setFill()
        NSRect(x: band.minX, y: band.minY, width: band.width, height: 1).intersection(rect).fill(using: .sourceOver)
        NSRect(x: band.minX, y: band.maxY - 1, width: band.width, height: 1).intersection(rect).fill(using: .sourceOver)
    }
}
