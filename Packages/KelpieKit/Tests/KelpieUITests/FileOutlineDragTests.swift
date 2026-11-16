import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// A drop must run one move into the folder the drop rule picks, and nothing when the rule or the source refuses it.
@MainActor
final class FileOutlineDragTests {
    private static var windows: [NSWindow] = []
    private let model = WorkspaceModel()
    private let coordinator: FileOutline.Coordinator
    private let outline: NSOutlineView
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
    private var ran: [(String, [String: String])] = []
    private var boards: [NSPasteboard] = []

    init() {
        coordinator = FileOutline.Coordinator(model: model)
        outline = FileOutline.makeOutline(coordinator: coordinator)
        outline.frame = NSRect(x: 0, y: 0, width: 300, height: 300)
        window.isReleasedWhenClosed = false
        Self.windows.append(window)
        window.contentView?.addSubview(outline)
        model.commands = { [unowned self] command, arguments in ran.append((command.id.rawValue, arguments)) }
        coordinator.update(tree(), in: outline)
    }

    isolated deinit {
        for board in boards {
            board.releaseGlobally()
        }
    }

    private func tree() -> FileTree {
        var tree = FileTree(root: "/r")
        tree.load([
            FolderEntry(name: "docs", path: "/r/docs", isFolder: true),
            FolderEntry(name: "src", path: "/r/src", isFolder: true),
            FolderEntry(name: "a.md", path: "/r/a.md", isFolder: false),
            FolderEntry(name: "b.md", path: "/r/b.md", isFolder: false),
        ], in: "/r")
        _ = tree.expand("/r/src")
        tree.load([
            FolderEntry(name: "core", path: "/r/src/core", isFolder: true),
            FolderEntry(name: "main.swift", path: "/r/src/main.swift", isFolder: false),
        ], in: "/r/src")
        return tree
    }

    private func item(_ path: String) -> Any? {
        (0 ..< outline.numberOfRows).lazy.compactMap { self.outline.item(atRow: $0) }.first { $0 as? String == path }
    }

    private func board() -> NSPasteboard {
        let board = NSPasteboard(name: NSPasteboard.Name("kelpie-test-\(UUID().uuidString)"))
        boards.append(board)
        return board
    }

    @Test func aDragTurnsOffTheRowsPointingHandUntilItEnds() {
        coordinator.dragBegan(in: outline)
        #expect(!window.areCursorRectsEnabled)

        coordinator.dragEnded(in: outline)
        #expect(window.areCursorRectsEnabled)
    }

    /// The hover asks before its delay runs out, so the answer must not read the folder, which would open it early.
    @Test func aFolderHoveredDuringADragIsOnlyAskedAndOpensWhenAppKitOpensIt() {
        coordinator.dragBegan(in: outline)
        let docs = item("/r/docs")
        #expect(coordinator.outlineView(outline, shouldExpandItem: docs as Any))
        #expect(!outline.isItemExpanded(docs))

        outline.expandItem(docs)
        coordinator.dragEnded(in: outline)

        #expect(outline.isItemExpanded(docs))
    }

    /// A reload would show the rows at once, so the folder slides open with them instead.
    @Test func theRowsOfAFolderOpenedByADragArriveWithoutAReload() throws {
        coordinator.dragBegan(in: outline)
        let docs = try #require(item("/r/docs"))
        outline.expandItem(docs)
        let cell = outline.view(atColumn: 0, row: outline.row(forItem: docs), makeIfNecessary: true)

        var read = tree()
        _ = read.expand("/r/docs")
        read.load([FolderEntry(name: "guide.md", path: "/r/docs/guide.md", isFolder: false)], in: "/r/docs")
        coordinator.update(read, in: outline)
        coordinator.dragEnded(in: outline)

        #expect(outline.isItemExpanded(docs))
        #expect(item("/r/docs/guide.md") != nil)
        #expect(outline.view(atColumn: 0, row: outline.row(forItem: docs), makeIfNecessary: false) === cell)
    }

    /// AppKit asks the data source for one writer per dragged row and puts them all on the drag's pasteboard.
    private func drag(_ paths: String...) throws -> DragInfo {
        let board = board()
        board.clearContents()
        try board.writeObjects(paths.map(writer))
        return DragInfo(board: board, source: outline)
    }

    private func writer(_ path: String) throws -> any NSPasteboardWriting {
        let row = try #require(item(path))
        return try #require(coordinator.outlineView(outline, pasteboardWriterForItem: row))
    }

    private func drop(_ info: DragInfo, on path: String?, at index: Int = NSOutlineViewDropOnItemIndex) -> (NSDragOperation, Bool) {
        let target = path.flatMap(item)
        let operation = coordinator.outlineView(outline, validateDrop: info, proposedItem: target, proposedChildIndex: index)
        return (operation, coordinator.outlineView(outline, acceptDrop: info, item: target, childIndex: index))
    }

    @Test func aDropOnAFolderRowMovesEveryDraggedEntryIntoIt() throws {
        let (operation, accepted) = try drop(drag("/r/a.md", "/r/b.md"), on: "/r/docs")

        #expect(operation == .move)
        #expect(accepted)
        #expect(ran.map(\.0) == ["files.move"])
        #expect(ran.map(\.1) == [["paths": "/r/a.md\n/r/b.md", "into": "/r/docs"]])
    }

    /// Finder copies files and a terminal pastes their paths from file URLs.
    @Test func eachRowWritesItsFileURL() throws {
        let board = board()
        board.clearContents()

        try board.writeObjects([writer("/r/src"), writer("/r/src/main.swift")])

        #expect(board.readObjects(forClasses: [NSURL.self]) as? [URL] == [URL(filePath: "/r/src"), URL(filePath: "/r/src/main.swift")])
    }

    @Test func aDragMovesInsideTheAppAndOnlyCopiesOutside() {
        let session = NSDraggingSession()

        #expect(outline.draggingSession(session, sourceOperationMaskFor: .withinApplication) == .move)
        #expect(outline.draggingSession(session, sourceOperationMaskFor: .outsideApplication) == .copy)
    }

    @Test func aFolderDroppedIntoItsOwnFolderIsRefused() throws {
        let (operation, accepted) = try drop(drag("/r/a.md", "/r/src"), on: "/r/src/core")

        #expect(operation == [])
        #expect(!accepted)
        #expect(ran.isEmpty)
    }

    @Test func aDropIntoTheFolderThatHoldsEveryEntryDoesNothing() throws {
        let (operation, accepted) = try drop(drag("/r/a.md", "/r/b.md"), on: "/r/b.md")

        #expect(operation == [])
        #expect(!accepted)
        #expect(ran.isEmpty)
    }

    @Test func aDropOnAFileRowLandsInTheFolderThatHoldsIt() throws {
        let (operation, _) = try drop(drag("/r/a.md"), on: "/r/src/main.swift")

        #expect(operation == .move)
        #expect(ran.map(\.1) == [["paths": "/r/a.md", "into": "/r/src"]])
    }

    @Test func aDropOnTheEmptyAreaLandsInTheFolderOfTheSpace() throws {
        let (operation, _) = try drop(drag("/r/src/main.swift"), on: nil)

        #expect(operation == .move)
        #expect(ran.map(\.1) == [["paths": "/r/src/main.swift", "into": "/r"]])
    }

    @Test func aDropBetweenRowsLandsInTheFolderThatHoldsThem() throws {
        _ = try drop(drag("/r/a.md"), on: "/r/src", at: 1)
        _ = try drop(drag("/r/src/main.swift"), on: nil, at: 3)

        #expect(ran.map(\.1) == [["paths": "/r/a.md", "into": "/r/src"], ["paths": "/r/src/main.swift", "into": "/r"]])
    }

    @Test func rowsOfAFilterResultDropOnItsFolders() throws {
        coordinator.update(FileTree(root: "/r", matches: [
            ListedFile(path: "src/core/a.tsx", isIgnored: false),
            ListedFile(path: "docs/b.tsx", isIgnored: false),
        ], visibility: FileVisibility()), in: outline)

        let (operation, _) = try drop(drag("/r/docs/b.tsx"), on: "/r/src/core/a.tsx")

        #expect(operation == .move)
        #expect(ran.map(\.1) == [["paths": "/r/docs/b.tsx", "into": "/r/src/core"]])
    }

    /// Another app's drag has no source in this process.
    @Test func aDropFromAnotherAppIsRefused() {
        let board = board()
        board.clearContents()
        board.writeObjects([URL(filePath: "/r/a.md") as NSURL])

        let (operation, accepted) = drop(DragInfo(board: board, source: nil), on: "/r/docs")

        #expect(operation == [])
        #expect(!accepted)
        #expect(ran.isEmpty)
    }
}

@MainActor
private final class DragInfo: NSObject, NSDraggingInfo {
    let draggingPasteboard: NSPasteboard
    let draggingSource: Any?
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 0

    init(board: NSPasteboard, source: Any?) {
        draggingPasteboard = board
        draggingSource = source
    }

    var draggingDestinationWindow: NSWindow? { nil }
    var draggingSourceOperationMask: NSDragOperation { .move }
    var draggingLocation: NSPoint { .zero }
    var draggedImageLocation: NSPoint { .zero }
    nonisolated var draggedImage: NSImage? { nil }
    var draggingSequenceNumber: Int { 0 }
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }

    func slideDraggedImage(to _: NSPoint) {}

    func enumerateDraggingItems(
        options _: NSDraggingItemEnumerationOptions = [],
        for _: NSView?,
        classes _: [AnyClass],
        searchOptions _: [NSPasteboard.ReadingOptionKey: Any] = [:],
        using _: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void,
    ) {}

    func resetSpringLoading() {}
}
