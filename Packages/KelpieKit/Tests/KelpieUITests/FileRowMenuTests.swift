import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// The menu of a row in the Files section must act on that row's path and keep its groups in the order of the spec.
@MainActor
struct FileRowMenuTests {
    private let file = FolderEntry(name: "README.md", path: "/r/README.md", isFolder: false)
    private let folder = FolderEntry(name: "src", path: "/r/src", isFolder: true)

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
        ]
    }

    private func trashItem(_ path: String) -> FileRowMenuEntry {
        .item(FileRowMenuItem(
            title: "Move to Trash", action: .run(.trashFile, ["path": path]),
            shortcut: MenuShortcut(key: "\u{8}", modifiers: [.command]), isDestructive: true,
        ))
    }

    @Test func aFileGetsTheCopyItemsThenOpenThenMoveToTrash() {
        #expect(FileRowMenu.entries(for: file) == copyItems("/r/README.md") + [
            .separator,
            .item(FileRowMenuItem(title: "Open", action: .open("/r/README.md"))),
            .separator,
            trashItem("/r/README.md"),
        ])
    }

    @Test func aFolderGetsTheCopyItemsThenMoveToTrashAndNoOpen() {
        #expect(FileRowMenu.entries(for: folder) == copyItems("/r/src") + [.separator, trashItem("/r/src")])
    }

    @Test func theEmptyAreaGetsNoItemsYet() {
        #expect(FileRowMenu.entries(for: nil).isEmpty)
    }
}
