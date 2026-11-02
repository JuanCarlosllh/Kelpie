@testable import KelpieCore
import Testing

/// The tree reads folders only when they open, and a change on disk must reload only what the user can see.
struct FileTreeTests {
    private func entry(_ path: String, folder: Bool = false) -> FolderEntry {
        FolderEntry(name: String(path.split(separator: "/").last ?? ""), path: path, isFolder: folder)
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
}
