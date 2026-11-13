import AppKit
@testable import KelpieUI
import Testing

/// Copy must paste as the file in Finder and as its path in a terminal, and Copy Path as plain text.
@MainActor
struct FilesPasteboardTests {
    private let board = NSPasteboard(name: NSPasteboard.Name("kelpie-test-\(UUID().uuidString)"))

    @Test func copyingAFilePutsItsFileURLOnTheBoard() {
        defer { board.releaseGlobally() }
        board.setString("old", forType: .string)

        FilesPasteboard.copy(files: ["/r/src/a b.swift"], to: board)

        let urls = board.readObjects(forClasses: [NSURL.self]) as? [URL]
        #expect(urls == [URL(filePath: "/r/src/a b.swift")])
        #expect(board.string(forType: .string) != "old")
    }

    @Test func copyingSeveralFilesPutsEveryFileURLOnTheBoardInOrder() {
        defer { board.releaseGlobally() }

        FilesPasteboard.copy(files: ["/r/b.swift", "/r/src", "/r/a.md"], to: board)

        let urls = board.readObjects(forClasses: [NSURL.self]) as? [URL]
        #expect(urls == [URL(filePath: "/r/b.swift"), URL(filePath: "/r/src"), URL(filePath: "/r/a.md")])
    }

    @Test func copyingAPathPutsItAsText() {
        defer { board.releaseGlobally() }
        board.setString("old", forType: .string)

        FilesPasteboard.copy(text: "src/a.swift", to: board)

        #expect(board.string(forType: .string) == "src/a.swift")
    }
}
