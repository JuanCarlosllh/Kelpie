import AppKit
import KelpieCore

struct MenuShortcut: Equatable {
    static let backspace = "\u{8}"
    static let f2Key = "\u{F705}"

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

    /// Several rows get only the items that apply to many entries, each running once with every path.
    static func entries(for rows: [FolderEntry], editors: [ExternalEditor] = []) -> [FileRowMenuEntry] {
        let groups = allCases.map { $0.entries(for: rows, editors: editors) }.filter { !$0.isEmpty }
        return Array(groups.joined(separator: [.separator]))
    }

    static func item(matching event: NSEvent, for rows: [FolderEntry]) -> FileRowMenuItem? {
        entries(for: rows).lazy.compactMap { entry in
            if case let .item(item) = entry, item.shortcut?.matches(event) == true { item } else { nil }
        }.first
    }

    private func entries(for rows: [FolderEntry], editors: [ExternalEditor]) -> [FileRowMenuEntry] {
        guard let row = rows.first else { return self == .create ? Self.createItems(in: nil) : [] }
        guard rows.count == 1 else { return entries(forSeveral: rows) }
        let path = ["path": row.path]
        switch self {
        case .create:
            return Self.createItems(in: row)
        case .copy:
            return Self.copyItems(path)
        case .open:
            let openWith = editors.map { FileRowMenuItem(title: $0.name, action: .run(.openFilesWith, path.merging(["app": $0.id]) { $1 })) }
            return (row.isFolder ? [] : [
                .item(FileRowMenuItem(title: "Open", action: .open(row.path))),
                .item(FileRowMenuItem(title: CommandDescriptor.openFileInBrowser.title, action: .run(.openFileInBrowser, path))),
            ])
                + (openWith.isEmpty ? [] : [.submenu(CommandDescriptor.openFilesWith.title, openWith)])
                + [Self.reveal(path)]
        case .change:
            let rename = FileRowMenuItem(
                title: CommandDescriptor.renameFile.title, action: .rename(row.path), shortcut: MenuShortcut(key: MenuShortcut.f2Key, modifiers: []),
            )
            return [.item(rename), Self.trash(path)]
        }
    }

    private func entries(forSeveral rows: [FolderEntry]) -> [FileRowMenuEntry] {
        let paths = ["paths": FilePaths.listing(rows.map(\.path))]
        switch self {
        case .create: return []
        case .copy: return Self.copyItems(paths)
        case .open: return [Self.reveal(paths)]
        case .change: return [Self.trash(paths)]
        }
    }

    private static func copyItems(_ paths: [String: String]) -> [FileRowMenuEntry] {
        [
            .item(FileRowMenuItem(title: CommandDescriptor.copyFile.title, action: .run(.copyFile, paths))),
            .item(FileRowMenuItem(
                title: CommandDescriptor.copyFilePath.title, action: .run(.copyFilePath, paths),
                shortcut: MenuShortcut(key: "c", modifiers: [.command, .option]),
            )),
            .item(FileRowMenuItem(
                title: "Copy Relative Path", action: .run(.copyFilePath, paths.merging(["relative": "true"]) { $1 }),
                shortcut: MenuShortcut(key: "c", modifiers: [.command, .option, .shift]),
            )),
            .item(FileRowMenuItem(title: CommandDescriptor.duplicateFile.title, action: .run(.duplicateFile, paths))),
        ]
    }

    private static func reveal(_ paths: [String: String]) -> FileRowMenuEntry {
        .item(FileRowMenuItem(title: "Reveal in Finder", action: .run(.showFilesInFinder, paths)))
    }

    private static func trash(_ paths: [String: String]) -> FileRowMenuEntry {
        .item(FileRowMenuItem(
            title: CommandDescriptor.trashFile.title, action: .run(.trashFile, paths),
            shortcut: MenuShortcut(key: MenuShortcut.backspace, modifiers: [.command]), isDestructive: true,
        ))
    }
}

extension FileRowMenu {
    /// A folder row creates inside itself, a file row beside itself, and the empty area in the root.
    private static func createItems(in row: FolderEntry?) -> [FileRowMenuEntry] {
        let folder = row.map { ["path": $0.isFolder ? $0.path : ($0.path as NSString).deletingLastPathComponent] } ?? [:]
        return [CommandDescriptor.newFile, .newFolder].map { .item(FileRowMenuItem(title: $0.title, action: .create($0, folder))) }
    }
}
