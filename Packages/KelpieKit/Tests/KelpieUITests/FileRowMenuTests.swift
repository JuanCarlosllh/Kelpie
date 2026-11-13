import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// The menu of a row in the Files section must act on that row's path and keep its groups in the order of the spec.
@MainActor
struct FileRowMenuTests {
    private let file = FolderEntry(name: "README.md", path: "/r/README.md", isFolder: false)
    private let folder = FolderEntry(name: "src", path: "/r/src", isFolder: true)

    private func createItems(in folder: [String: String]) -> [FileRowMenuEntry] {
        [
            .item(FileRowMenuItem(title: "New File", action: .create(.newFile, folder))),
            .item(FileRowMenuItem(title: "New Folder", action: .create(.newFolder, folder))),
        ]
    }

    private func copyItems(_ path: String) -> [FileRowMenuEntry] {
        [
            .item(FileRowMenuItem(title: "Copy", action: .run(.copyFile, ["path": path]))),
            .item(FileRowMenuItem(
                title: "Copy Path", action: .run(.copyFilePath, ["path": path]), shortcut: MenuShortcut(key: "c", modifiers: [.command, .option]),
            )),
            .item(FileRowMenuItem(
                title: "Copy Relative Path", action: .run(.copyFilePath, ["path": path, "relative": "true"]),
                shortcut: MenuShortcut(key: "c", modifiers: [.command, .option, .shift]),
            )),
            .item(FileRowMenuItem(title: "Duplicate", action: .run(.duplicateFile, ["path": path]))),
        ]
    }

    private let editors = [ExternalEditor("dev.zed.Zed", "Zed"), ExternalEditor("com.microsoft.VSCode", "Visual Studio Code")]

    private func openWith(_ path: String) -> FileRowMenuEntry {
        .submenu("Open With", [
            FileRowMenuItem(title: "Zed", action: .run(.openFilesWith, ["app": "dev.zed.Zed", "path": path])),
            FileRowMenuItem(title: "Visual Studio Code", action: .run(.openFilesWith, ["app": "com.microsoft.VSCode", "path": path])),
        ])
    }

    private func reveal(_ path: String) -> FileRowMenuEntry {
        .item(FileRowMenuItem(title: "Reveal in Finder", action: .run(.showFilesInFinder, ["path": path])))
    }

    private func renameItem(_ path: String) -> FileRowMenuEntry {
        .item(FileRowMenuItem(title: "Rename", action: .rename(path), shortcut: MenuShortcut(key: "\u{F705}", modifiers: [])))
    }

    private func trashItem(_ path: String) -> FileRowMenuEntry {
        .item(FileRowMenuItem(
            title: "Move to Trash", action: .run(.trashFile, ["path": path]),
            shortcut: MenuShortcut(key: "\u{8}", modifiers: [.command]), isDestructive: true,
        ))
    }

    @Test func aFileGetsNewItemsBesideItThenCopyItemsThenOpenOpenWithAndRevealThenRenameAndMoveToTrash() {
        #expect(FileRowMenu.entries(for: [file], editors: editors) == createItems(in: ["path": "/r"]) + [.separator] + copyItems("/r/README.md") + [
            .separator,
            .item(FileRowMenuItem(title: "Open", action: .open("/r/README.md"))),
            .item(FileRowMenuItem(title: "Open in Browser", action: .run(.openFileInBrowser, ["path": "/r/README.md"]))),
            openWith("/r/README.md"),
            reveal("/r/README.md"),
            .separator,
            renameItem("/r/README.md"),
            trashItem("/r/README.md"),
        ])
    }

    @Test func aFolderGetsNewItemsInsideItThenCopyItemsThenOpenWithAndRevealButNoOpenThenRenameAndMoveToTrash() {
        #expect(FileRowMenu.entries(for: [folder], editors: editors) == createItems(in: ["path": "/r/src"]) + [.separator] + copyItems("/r/src") + [
            .separator, openWith("/r/src"), reveal("/r/src"), .separator, renameItem("/r/src"), trashItem("/r/src"),
        ])
    }

    @Test func openWithIsLeftOutWhenNoEditorIsInstalled() {
        #expect(FileRowMenu.entries(for: [folder], editors: []) == createItems(in: ["path": "/r/src"]) + [.separator] + copyItems("/r/src") + [
            .separator, reveal("/r/src"), .separator, renameItem("/r/src"), trashItem("/r/src"),
        ])
    }

    @Test func severalRowsGetOnlyTheItemsForManyEntriesEachRunningOnceWithEveryPathInTheGroupOrder() {
        let paths = ["paths": "/r/README.md\n/r/src"]

        #expect(FileRowMenu.entries(for: [file, folder], editors: editors) == [
            .item(FileRowMenuItem(title: "Copy", action: .run(.copyFile, paths))),
            .item(FileRowMenuItem(
                title: "Copy Path", action: .run(.copyFilePath, paths), shortcut: MenuShortcut(key: "c", modifiers: [.command, .option]),
            )),
            .item(FileRowMenuItem(
                title: "Copy Relative Path", action: .run(.copyFilePath, paths.merging(["relative": "true"]) { $1 }),
                shortcut: MenuShortcut(key: "c", modifiers: [.command, .option, .shift]),
            )),
            .item(FileRowMenuItem(title: "Duplicate", action: .run(.duplicateFile, paths))),
            .separator,
            .item(FileRowMenuItem(title: "Reveal in Finder", action: .run(.showFilesInFinder, paths))),
            .separator,
            .item(FileRowMenuItem(
                title: "Move to Trash", action: .run(.trashFile, paths),
                shortcut: MenuShortcut(key: "\u{8}", modifiers: [.command]), isDestructive: true,
            )),
        ])
    }

    @Test func theEmptyAreaGetsOnlyNewFileAndNewFolderInTheRoot() {
        #expect(FileRowMenu.entries(for: [], editors: editors) == createItems(in: [:]))
    }
}
