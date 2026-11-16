@testable import KelpieCore
import Testing

/// The tree reads folders only when they open, and a change on disk must reload only what the user can see.
struct FileTreeTests {
    private func entry(_ path: String, folder: Bool = false, ignored: Bool = false) -> FolderEntry {
        FolderEntry(name: String(path.split(separator: "/").last ?? ""), path: path, isFolder: folder, isIgnored: ignored)
    }

    private func project() -> FileTree {
        var tree = FileTree(root: "/r")
        tree.load([
            entry("/r/.github", folder: true), entry("/r/build", folder: true, ignored: true), entry("/r/src", folder: true),
            entry("/r/.gitignore"), entry("/r/debug.log", ignored: true), entry("/r/README.md"),
        ], in: "/r")
        return tree
    }

    @Test func foldersComeFirstThenFilesInFinderOrder() {
        var tree = FileTree(root: "/r")

        tree.load([
            entry("/r/b.txt"), entry("/r/src", folder: true), entry("/r/A.md"),
            entry("/r/file10.txt"), entry("/r/file2.txt"), entry("/r/Docs", folder: true),
        ], in: "/r")

        #expect(tree.children(of: "/r")?.map(\.name) == ["Docs", "src", "A.md", "b.txt", "file2.txt", "file10.txt"])
    }

    @Test func aFolderIsReadWhenItOpensAndForgottenWhenItCloses() {
        var tree = FileTree(root: "/r")

        let first = tree.expand("/r/src")
        tree.load([entry("/r/src/a.swift")], in: "/r/src")
        let again = tree.expand("/r/src")
        #expect(first)
        #expect(!again)
        #expect(tree.children(of: "/r/src")?.map(\.name) == ["a.swift"])

        tree.collapse("/r/src")
        let reopened = tree.expand("/r/src")
        #expect(tree.children(of: "/r/src") == nil)
        #expect(reopened)
    }

    @Test func closingAFolderClosesTheFoldersInsideIt() {
        var tree = FileTree(root: "/r")
        _ = tree.expand("/r/src")
        _ = tree.expand("/r/src/views")
        _ = tree.expand("/r/srcs")

        tree.collapse("/r/src")

        #expect(!tree.isExpanded("/r/src/views"))
        #expect(tree.isExpanded("/r/srcs"))
    }

    @Test func aChangeReloadsOnlyTheShownFoldersThatHoldIt() {
        var tree = FileTree(root: "/r")
        tree.load([entry("/r/src", folder: true), entry("/r/docs", folder: true)], in: "/r")
        _ = tree.expand("/r/src")
        tree.load([entry("/r/src/a.swift")], in: "/r/src")

        let touched = tree.folders(touchedBy: ["/r/src/a.swift", "/r/docs/x.md", "/r/new.txt", "/other/z.txt", "/r/src"])

        #expect(touched == ["/r", "/r/src"])
    }

    @Test func anotherRootStartsAnEmptyTreeAndTheSameRootKeepsIt() {
        var tree = FileTree(root: "/r")
        tree.load([entry("/r/a.txt")], in: "/r")
        _ = tree.expand("/r/src")

        tree.show(root: "/r")
        #expect(tree.isExpanded("/r/src"))

        tree.show(root: "/s")
        #expect(tree.root == "/s")
        #expect(!tree.isExpanded("/r/src"))
        #expect(tree.children(of: "/r") == nil)
    }

    @Test func theTreeLeavesOutWhatTheVisibilityHides() {
        var tree = project()

        #expect(tree.children(of: "/r")?.map(\.name) == [".github", "src", ".gitignore", "README.md"])

        tree.show(FileVisibility(showsHidden: false, showsIgnored: true))
        #expect(tree.children(of: "/r")?.map(\.name) == ["build", "src", "debug.log", "README.md"])
    }

    /// A folder out of sight would keep a listing that goes stale, so hiding it closes it as a click would.
    @Test func hidingAnOpenFolderClosesAndForgetsIt() {
        var tree = project()
        tree.show(FileVisibility(showsHidden: true, showsIgnored: true))
        _ = tree.expand("/r/build")
        tree.load([entry("/r/build/out", folder: true, ignored: true)], in: "/r/build")
        _ = tree.expand("/r/build/out")
        _ = tree.expand("/r/src")

        tree.show(FileVisibility(showsHidden: true, showsIgnored: false))

        #expect(!tree.isExpanded("/r/build"))
        #expect(!tree.isExpanded("/r/build/out"))
        #expect(tree.children(of: "/r/build") == nil)
        #expect(tree.isExpanded("/r/src"))
    }

    @Test func anotherRootKeepsTheVisibility() {
        var tree = project()
        tree.show(FileVisibility(showsHidden: false, showsIgnored: false))

        tree.show(root: "/s")

        #expect(tree.visibility == FileVisibility(showsHidden: false, showsIgnored: false))
    }

    /// Refresh rereads exactly these, so a folder left out would show stale files.
    @Test func theLoadedFoldersAreTheRootAndEveryOpenFolder() {
        var tree = project()
        _ = tree.expand("/r/src")
        _ = tree.expand("/r/src/views")

        #expect(tree.loadedFolders == ["/r", "/r/src", "/r/src/views"])
        #expect(FileTree().loadedFolders.isEmpty)
    }

    @Test func aReloadThatLosesAnOpenFolderForgetsItAndWhatItHeld() {
        var tree = project()
        _ = tree.expand("/r/src")
        _ = tree.expand("/r/src/views")
        tree.load([entry("/r/src/views/a.swift")], in: "/r/src/views")

        tree.load([entry("/r/.github", folder: true), entry("/r/README.md")], in: "/r")

        #expect(!tree.isExpanded("/r/src"))
        #expect(!tree.isExpanded("/r/src/views"))
        #expect(tree.children(of: "/r/src/views") == nil)
    }

    /// `state` reports these, so they must be what the outline shows and in its order.
    @Test func rowsAreTheVisibleEntriesInOutlineOrder() {
        var tree = project()
        _ = tree.expand("/r/src")
        tree.load([entry("/r/src/main.swift"), entry("/r/src/views", folder: true)], in: "/r/src")
        _ = tree.expand("/r/.github")

        #expect(tree.rows(limit: 100) == [".github/", "src/", "src/views/", "src/main.swift", ".gitignore", "README.md"])
        #expect(tree.rows(limit: 2) == [".github/", "src/"])
    }

    /// Filter results show every match under its folders, all open, as Xcode's navigator filter does.
    /// `state` reports the selection in the form of the rows, so a test can compare the two.
    @Test func chosenEntriesAreNamedAsTheRowsNameThem() {
        let tree = project()

        #expect(tree.rows(of: [entry("/r/src", folder: true), entry("/r/src/views/main.swift")]) == ["src/", "src/views/main.swift"])
    }

    @Test func resultsHoldEveryMatchUnderItsOpenFolders() {
        let tree = FileTree(root: "/r", matches: [
            ListedFile(path: "src/core/a.tsx", isIgnored: false), ListedFile(path: "src/b.tsx", isIgnored: false), ListedFile(
                path: "docs/c.md",
                isIgnored: false,
            ),
        ], visibility: FileVisibility())

        #expect(tree.isFixed)
        #expect(!FileTree(root: "/r").isFixed)
        #expect(tree.children(of: "/r")?.map(\.name) == ["docs", "src"])
        #expect(tree.children(of: "/r/src")?.map(\.name) == ["core", "b.tsx"])
        #expect(tree.isExpanded("/r/src/core"))
        #expect(tree.rows(limit: 100) == ["docs/", "docs/c.md", "src/", "src/core/", "src/core/a.tsx", "src/b.tsx"])
    }

    @Test func aResultFolderIsIgnoredOnlyWhenEveryMatchInsideIsIgnored() {
        let tree = FileTree(root: "/r", matches: [
            ListedFile(path: "build/x.o", isIgnored: true), ListedFile(path: "build/y.txt", isIgnored: false), ListedFile(path: "out/z.o", isIgnored: true),
        ], visibility: FileVisibility(showsHidden: true, showsIgnored: true))

        #expect(tree.children(of: "/r")?.map(\.isIgnored) == [false, true])
    }
}
