import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// The outline must show exactly what the tree model holds, in its order, or a click opens a different file than the one under the pointer.
@MainActor
struct FileOutlineTests {
    /// AppKit's autofill check runs after the test on the window it focused, so the window must outlive the test.
    private static var windows: [NSWindow] = []

    private func entry(_ path: String, folder: Bool = false) -> FolderEntry {
        FolderEntry(name: String(path.split(separator: "/").last ?? ""), path: path, isFolder: folder)
    }

    private func tree() -> FileTree {
        var tree = FileTree(root: "/r")
        tree.load([entry("/r/src", folder: true), entry("/r/docs", folder: true), entry("/r/README.md")], in: "/r")
        _ = tree.expand("/r/src")
        tree.load([entry("/r/src/b.swift"), entry("/r/src/a.swift")], in: "/r/src")
        return tree
    }

    private func outline(showing tree: FileTree) -> (FileOutline.Coordinator, NSOutlineView) {
        let coordinator = FileOutline.Coordinator(model: WorkspaceModel())
        let outline = FileOutline.makeOutline(coordinator: coordinator)
        coordinator.update(tree, in: outline)
        return (coordinator, outline)
    }

    private func paths(in outline: NSOutlineView) -> [String] {
        (0 ..< outline.numberOfRows).compactMap { outline.item(atRow: $0) as? String }
    }

    @Test func rowsFollowTheTreeWithOpenFoldersShowingTheirFiles() {
        let (_, outline) = outline(showing: tree())

        #expect(paths(in: outline) == ["/r/docs", "/r/src", "/r/src/a.swift", "/r/src/b.swift", "/r/README.md"])
        #expect(outline.level(forRow: 2) == 1)
    }

    @Test func foldersCanOpenAndFilesCannot() {
        let (coordinator, outline) = outline(showing: tree())

        #expect(coordinator.outlineView(outline, isItemExpandable: "/r/docs"))
        #expect(!coordinator.outlineView(outline, isItemExpandable: "/r/README.md"))
    }

    @Test func anEmptyFolderShowsNoArrowUntilRowsAppearInIt() {
        var listed = tree()
        listed.load([entry("/r/src", folder: true), FolderEntry(name: "empty", path: "/r/empty", isFolder: true, isEmpty: true)], in: "/r")
        let (coordinator, outline) = outline(showing: listed)
        #expect(!coordinator.outlineView(outline, isItemExpandable: "/r/empty"))

        _ = listed.expand("/r/empty")
        listed.load([entry("/r/empty/new.md")], in: "/r/empty")
        coordinator.update(listed, in: outline)

        #expect(coordinator.outlineView(outline, isItemExpandable: "/r/empty"))
        #expect(paths(in: outline).contains("/r/empty/new.md"))
    }

    @Test func activatingAFileOpensItAndAFolderTogglesIt() {
        let (coordinator, outline) = outline(showing: tree())

        #expect(coordinator.activation(ofRow: 4, in: outline) == .open("/r/README.md"))
        #expect(coordinator.activation(ofRow: 0, in: outline) == .toggle("/r/docs"))
        #expect(coordinator.activation(ofRow: 9, in: outline) == nil)
    }

    @Test func aClosedFolderLeavesItsFilesOut() {
        var closed = tree()
        closed.collapse("/r/src")
        let (_, outline) = outline(showing: closed)

        #expect(paths(in: outline) == ["/r/docs", "/r/src", "/r/README.md"])
    }

    /// Every folder load reloads the outline, and Return must still open the file the user selected.
    @Test func theSelectionStaysOnItsFileWhenAFolderAboveItOpens() {
        let (coordinator, outline) = outline(showing: tree())
        outline.selectRowIndexes([4], byExtendingSelection: false)

        var opened = tree()
        _ = opened.expand("/r/docs")
        opened.load([entry("/r/docs/guide.md")], in: "/r/docs")
        coordinator.update(opened, in: outline)

        #expect(outline.item(atRow: outline.selectedRow) as? String == "/r/README.md")
    }

    /// Return must never open a file that is no longer on screen.
    @Test func aSelectionThatLeavesTheOutlineIsDropped() {
        var closed = tree()
        closed.collapse("/r/src")
        var otherSpace = FileTree(root: "/other")
        otherSpace.load([entry("/other/README.md")], in: "/other")

        for next in [closed, otherSpace] {
            let (coordinator, outline) = outline(showing: tree())
            outline.selectRowIndexes([2], byExtendingSelection: false)
            coordinator.update(next, in: outline)

            #expect(outline.selectedRow == -1)
        }
    }

    private func results() -> FileTree {
        FileTree(root: "/r", matches: [
            ListedFile(path: "src/core/a.tsx", isIgnored: false),
            ListedFile(path: "build/b.o", isIgnored: true),
        ], visibility: FileVisibility(showsHidden: true, showsIgnored: true))
    }

    /// Filter results must show every match without a click, as Xcode's navigator filter does.
    @Test func filterResultsOpenEveryFolder() {
        let (_, outline) = outline(showing: results())

        #expect(paths(in: outline) == ["/r/build", "/r/build/b.o", "/r/src", "/r/src/core", "/r/src/core/a.tsx"])
    }

    @Test func aResultFolderClosedByHandShowsItsMatchesAgainWhenReopened() {
        let (_, outline) = outline(showing: results())

        outline.collapseItem(outline.item(atRow: 2))
        outline.expandItem(outline.item(atRow: 2), expandChildren: true)

        #expect(paths(in: outline).contains("/r/src/core/a.tsx"))
    }

    @Test func anIgnoredRowIsDimmedAndAReusedCellIsNot() throws {
        let (coordinator, outline) = outline(showing: results())

        let ignored = try #require(coordinator.outlineView(outline, viewFor: nil, item: "/r/build") as? NSTableCellView)
        #expect(ignored.textField?.textColor == .secondaryLabelColor)
        let plain = try #require(coordinator.outlineView(outline, viewFor: nil, item: "/r/src") as? NSTableCellView)
        #expect(plain.textField?.textColor == .labelColor)
    }

    /// Down from the filter field lands on a file, so Return opens it at once.
    @Test func movingInFromTheFilterSelectsTheFirstFile() throws {
        let (_, outline) = outline(showing: results())
        let view = try #require(outline as? FileOutlineView)

        view.selectFirstFile()

        #expect(outline.item(atRow: outline.selectedRow) as? String == "/r/build/b.o")
    }

    private func shownOutline() throws -> FileOutlineView {
        let (_, outline) = outline(showing: tree())
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 280, height: 400))
        scroll.documentView = outline
        let window = NSWindow(contentRect: scroll.frame, styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        Self.windows.append(window)
        window.contentView = scroll
        window.layoutIfNeeded()
        return try #require(outline as? FileOutlineView)
    }

    private func center(ofRow row: Int, in outline: NSOutlineView) -> NSPoint {
        let rect = outline.rect(ofRow: row)
        return outline.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil)
    }

    /// The fill must sit on the row the pointer rests on, or the user reads the wrong file as the one a click opens.
    @Test func onlyTheRowUnderThePointerShowsTheHover() throws {
        let outline = try shownOutline()

        outline.hover(at: center(ofRow: 2, in: outline))

        let hovered = (0 ..< outline.numberOfRows).filter { (outline.rowView(atRow: $0, makeIfNecessary: true) as? FileRowView)?.showsHover == true }
        #expect(hovered == [2])
    }

    /// The selection already marks its row, and a hover fill on top would hide the difference between the two.
    @Test func aSelectedRowShowsNoHover() throws {
        let outline = try shownOutline()
        outline.selectRowIndexes([2], byExtendingSelection: false)

        outline.hover(at: center(ofRow: 2, in: outline))

        #expect((outline.rowView(atRow: 2, makeIfNecessary: true) as? FileRowView)?.showsHover == false)
    }

    /// One click opens a file or a folder, and the second click of a double click must not close the folder again.
    @Test func oneClickActivatesItsRowAndASecondClickDoesNot() throws {
        let outline = try shownOutline()
        let file = center(ofRow: 4, in: outline)

        #expect(outline.activatedRow(clickAt: file, clickCount: 1) == 4)
        #expect(outline.activatedRow(clickAt: file, clickCount: 2) == nil)
    }

    /// The arrow opens and closes its folder by itself, so a toggle from the click would undo it.
    @Test func aClickOnTheDisclosureArrowLeavesTheFolderToTheArrow() throws {
        let outline = try shownOutline()
        let arrow = outline.frameOfOutlineCell(atRow: 1)
        try #require(!arrow.isEmpty)

        #expect(outline.activatedRow(clickAt: outline.convert(NSPoint(x: arrow.midX, y: arrow.midY), to: nil), clickCount: 1) == nil)
        #expect(outline.activatedRow(clickAt: center(ofRow: 1, in: outline), clickCount: 1) == 1)
    }

    @Test func aClickBelowTheRowsClearsTheSelection() throws {
        let outline = try shownOutline()
        outline.selectRowIndexes([2, 4], byExtendingSelection: false)
        let last = outline.rect(ofRow: outline.numberOfRows - 1)
        let point = outline.convert(NSPoint(x: last.midX, y: last.maxY + 40), to: nil)
        let target = try #require(outline.window?.contentView?.hitTest(point))

        try target.mouseDown(with: #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: outline.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 0,
        )))

        #expect(outline.selectedRowIndexes.isEmpty)
    }

    @Test func aFolderOpensOnlyOnceItsRowsAreRead() {
        let (coordinator, outline) = outline(showing: tree())

        outline.expandItem(outline.item(atRow: 0))
        #expect(!outline.isItemExpanded(outline.item(atRow: 0)))

        var read = tree()
        _ = read.expand("/r/docs")
        read.load([entry("/r/docs/guide.md")], in: "/r/docs")
        coordinator.update(read, in: outline)

        #expect(outline.isItemExpanded(outline.item(atRow: 0)))
        #expect(paths(in: outline) == ["/r/docs", "/r/docs/guide.md", "/r/src", "/r/src/a.swift", "/r/src/b.swift", "/r/README.md"])
    }

    /// A reload would cut the close animation short and redraw every row.
    @Test func anUpdateThatChangesNoShownRowKeepsTheRows() {
        let (coordinator, outline) = outline(showing: tree())
        outline.collapseItem(outline.item(atRow: 1))
        let cell = outline.view(atColumn: 0, row: 0, makeIfNecessary: true)

        var closed = tree()
        closed.collapse("/r/src")
        coordinator.update(closed, in: outline)

        #expect(paths(in: outline) == ["/r/docs", "/r/src", "/r/README.md"])
        #expect(outline.view(atColumn: 0, row: 0, makeIfNecessary: false) === cell)
    }

    /// Empty space below the last file opens nothing, so it keeps the arrow and shows no fill.
    @Test func theHandAndTheHoverStopAtTheLastRow() throws {
        let outline = try shownOutline()
        let last = outline.rect(ofRow: outline.numberOfRows - 1)

        outline.hover(at: outline.convert(NSPoint(x: last.midX, y: last.maxY + 40), to: nil))

        #expect(outline.hoveredRow == -1)
        #expect(outline.clickableRect == outline.rect(ofRow: 0).union(last))
    }
}
