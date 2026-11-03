import Foundation
import KelpieCore

/// The column width of every reader. A reader joins when it opens, and a change of the setting reaches all of them at once.
@MainActor
public final class MarkdownWidths: MarkdownConfiguring {
    private(set) var width: MarkdownWidth
    private let readers = NSHashTable<MarkdownContent>.weakObjects()

    public init(_ width: MarkdownWidth) {
        self.width = width
    }

    public func apply(_ width: MarkdownWidth) {
        self.width = width
        for reader in readers.allObjects {
            reader.show(width)
        }
    }

    func join(_ reader: MarkdownContent) {
        readers.add(reader)
        reader.show(width)
    }
}
