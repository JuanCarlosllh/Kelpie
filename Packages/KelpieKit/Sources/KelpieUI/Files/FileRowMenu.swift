import AppKit
import KelpieCore

struct MenuShortcut: Equatable {
    static let backspace = "\u{8}"

    let key: String
    let modifiers: NSEvent.ModifierFlags

    /// The Delete key types DEL, while a menu item shows ⌫ only for a backspace key equivalent.
    func matches(_ event: NSEvent) -> Bool {
        let pressed = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .numericPad, .function])
        let typed = event.charactersIgnoringModifiers?.lowercased().replacingOccurrences(of: "\u{7F}", with: Self.backspace)
        return pressed == modifiers && typed == key
    }
}

struct FileRowMenuItem: Equatable {
    enum Action: Equatable {
        case open(String)
        case run(CommandDescriptor, [String: String])
        case rename(String)
        case create(CommandDescriptor, [String: String])
    }

    let title: String
    let action: Action
    var shortcut: MenuShortcut?
    var isDestructive = false
}

enum FileRowMenuEntry: Equatable {
    case item(FileRowMenuItem)
    case submenu(String, [FileRowMenuItem])
    case separator
}

/// The groups of the menu in the order it shows them, with a separator between groups that hold items.
enum FileRowMenu: CaseIterable {
    case create
    case copy
    case open
    case change

    static func entries(for row: FolderEntry?, editors: [ExternalEditor] = []) -> [FileRowMenuEntry] {
        let groups = allCases.map { $0.entries(for: row, editors: editors) }.filter { !$0.isEmpty }
        return Array(groups.joined(separator: [.separator]))
    }

    static func item(matching event: NSEvent, for row: FolderEntry?) -> FileRowMenuItem? {
        entries(for: row).lazy.compactMap { entry in
            if case let .item(item) = entry, item.shortcut?.matches(event) == true { item } else { nil }
        }.first
    }

    private func entries(for row: FolderEntry?, editors: [ExternalEditor]) -> [FileRowMenuEntry] {
        guard let row else { return self == .create ? Self.createItems(in: nil) : [] }
        let path = ["path": row.path]
        switch self {
        case .create:
            return Self.createItems(in: row)
        case .copy:
            return [
                .item(FileRowMenuItem(title: CommandDescriptor.copyFile.title, action: .run(.copyFile, path))),
                .item(FileRowMenuItem(
                    title: CommandDescriptor.copyFilePath.title, action: .run(.copyFilePath, path),
                    shortcut: MenuShortcut(key: "c", modifiers: [.command, .option]),
                )),
                .item(FileRowMenuItem(
                    title: "Copy Relative Path", action: .run(.copyFilePath, path.merging(["relative": "true"]) { $1 }),
                    shortcut: MenuShortcut(key: "c", modifiers: [.command, .option, .shift]),
                )),
                .item(FileRowMenuItem(title: CommandDescriptor.duplicateFile.title, action: .run(.duplicateFile, path))),
            ]
        case .open:
            let openWith = editors.map { FileRowMenuItem(title: $0.name, action: .run(.openFilesWith, path.merging(["app": $0.id]) { $1 })) }
            return (row.isFolder ? [] : [
                .item(FileRowMenuItem(title: "Open", action: .open(row.path))),
                .item(FileRowMenuItem(title: CommandDescriptor.openFileInBrowser.title, action: .run(.openFileInBrowser, path))),
            ])
                + (openWith.isEmpty ? [] : [.submenu(CommandDescriptor.openFilesWith.title, openWith)])
                + [.item(FileRowMenuItem(title: "Reveal in Finder", action: .run(.showFilesInFinder, path)))]
        case .change:
            return [
                .item(FileRowMenuItem(title: "Rename", action: .rename(row.path), shortcut: MenuShortcut(key: "\u{F705}", modifiers: []))),
                .item(FileRowMenuItem(
                    title: CommandDescriptor.trashFile.title, action: .run(.trashFile, path),
                    shortcut: MenuShortcut(key: MenuShortcut.backspace, modifiers: [.command]), isDestructive: true,
                )),
            ]
        }
    }
}

extension FileRowMenu {
    /// A folder row creates inside itself, a file row beside itself, and the empty area in the root.
    private static func createItems(in row: FolderEntry?) -> [FileRowMenuEntry] {
        let folder = row.map { ["path": $0.isFolder ? $0.path : ($0.path as NSString).deletingLastPathComponent] } ?? [:]
        return [CommandDescriptor.newFile, .newFolder].map { .item(FileRowMenuItem(title: $0.title, action: .create($0, folder))) }
    }
}

extension WorkspaceModel {
    func perform(_ item: FileRowMenuItem) {
        switch item.action {
        case let .open(path): openFile(path)
        case let .run(command, arguments): run(command, arguments)
        case .rename, .create: break
        }
    }
}
