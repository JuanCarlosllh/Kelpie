import AppKit
import KelpieCore

/// The theme's colours with a light wash, so the rows follow light and dark mode and the code stays readable on them.
struct DiffPalette {
    private let added: NSColor
    private let removed: NSColor
    private let hunk: NSColor
    private let filler: NSColor
    private let addedWord: NSColor
    private let removedWord: NSColor
    /// A file's header: a band clearly apart from the code, edged by separators.
    private let header: NSColor
    private let headerEdge: NSColor

    init(colours: EditorColours) {
        added = colours.wash(\.added, alpha: 0.15)
        removed = colours.wash(\.removed, alpha: 0.15)
        hunk = colours.wash(\.modified, alpha: 0.08)
        filler = colours.wash(\.foreground, alpha: 0.04)
        addedWord = colours.wash(\.added, alpha: 0.35)
        removedWord = colours.wash(\.removed, alpha: 0.35)
        header = colours.wash(\.foreground, alpha: 0.14)
        headerEdge = colours.guide
    }

    func background(_ kind: DiffRow.Kind) -> NSColor? {
        switch kind {
        case .added: added
        case .removed: removed
        case .header: hunk
        case .filler: filler
        case .context, .note, .file: nil
        }
    }

    /// The changed words of a paired line, stronger than the wash of their row.
    func word(_ kind: DiffRow.Kind) -> NSColor? {
        switch kind {
        case .added: addedWord
        case .removed: removedWord
        case .header, .context, .note, .file, .filler: nil
        }
    }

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
    func drawHeader(in band: NSRect, clippedTo rect: NSRect) {
        header.setFill()
        band.intersection(rect).fill(using: .sourceOver)
        headerEdge.setFill()
        NSRect(x: band.minX, y: band.minY, width: band.width, height: 1).intersection(rect).fill(using: .sourceOver)
        NSRect(x: band.minX, y: band.maxY - 1, width: band.width, height: 1).intersection(rect).fill(using: .sourceOver)
    }
}
