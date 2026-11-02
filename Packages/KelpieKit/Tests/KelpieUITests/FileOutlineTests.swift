import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// The outline must show exactly what the tree model holds, in its order, or a click opens a different file than the one under the pointer.
@MainActor
struct FileOutlineTests {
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
}
