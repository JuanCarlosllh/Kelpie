import KelpieCore
import Testing

struct FileDropTests {
    private let root = "/r"
    private let docs = FolderEntry(name: "docs", path: "/r/docs", isFolder: true)
    private let readme = FolderEntry(name: "README.md", path: "/r/docs/README.md", isFolder: false)

    @Test func aFolderRowReceivesTheDrop() {
        #expect(FileDrop(dragging: ["/r/src/main.swift"], onto: docs, root: root) == .move(into: "/r/docs"))
    }

    @Test func aFileRowGivesTheFolderThatHoldsIt() {
        #expect(FileDrop(dragging: ["/r/src/main.swift"], onto: readme, root: root) == .move(into: "/r/docs"))
    }

    @Test func theEmptyAreaGivesTheFolderOfTheSpace() {
        #expect(FileDrop(dragging: ["/r/src/main.swift"], onto: nil, root: root) == .move(into: "/r"))
    }

    @Test func aFolderCannotLandInItselfOrBelowItself() {
        #expect(FileDrop(dragging: ["/r/src/main.swift", "/r/docs"], onto: docs, root: root) == .intoItself)
        #expect(FileDrop(dragging: ["/r/docs"], onto: readme, root: root) == .intoItself)
        #expect(FileDrop(dragging: ["/r"], onto: nil, root: root) == .intoItself)
    }

    @Test func aFolderMayLandInAFolderWhoseNameStartsLikeIt() {
        let docsOld = FolderEntry(name: "docs-old", path: "/r/docs-old", isFolder: true)

        #expect(FileDrop(dragging: ["/r/docs"], onto: docsOld, root: root) == .move(into: "/r/docs-old"))
    }

    @Test func aDropWhereEveryEntryAlreadySitsDoesNothing() {
        #expect(FileDrop(dragging: ["/r/docs/README.md", "/r/docs/guide.md"], onto: docs, root: root) == .alreadyThere)
        #expect(FileDrop(dragging: ["/r/docs"], onto: nil, root: root) == .alreadyThere)
    }

    @Test func aDropWhereSomeEntriesAlreadySitMovesTheRest() {
        #expect(FileDrop(dragging: ["/r/docs/README.md", "/r/src/main.swift"], onto: readme, root: root) == .move(into: "/r/docs"))
    }

    @Test func anEntryDraggedWithItsFolderGoesAlongWithThatFolder() {
        #expect(FileDrop(dragging: ["/r/docs", "/r/docs/guide/a.md"], onto: nil, root: root) == .alreadyThere)
    }
}
