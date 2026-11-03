import AppKit
import KelpieCore

struct InstalledEditor: Equatable, Identifiable {
    let editor: ExternalEditor
    let application: URL

    var id: String {
        editor.id
    }

    @MainActor
    var icon: NSImage {
        let icon = NSWorkspace.shared.icon(forFile: application.path(percentEncoded: false))
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }
}

enum InstalledEditors {
    static func current(lookup: (String) -> URL? = NSWorkspace.shared.urlForApplication(withBundleIdentifier:)) -> [InstalledEditor] {
        ExternalEditors.all.compactMap { editor in
            lookup(editor.id).map { InstalledEditor(editor: editor, application: $0) }
        }
    }
}
