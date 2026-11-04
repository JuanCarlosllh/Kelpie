import AppKit
import UniformTypeIdentifiers

@MainActor
enum FileIcon {
    static func image(named name: String, isFolder: Bool) -> NSImage {
        let type = isFolder ? UTType.folder : UTType(filenameExtension: (name as NSString).pathExtension) ?? .data
        let icon = NSWorkspace.shared.icon(for: type)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }
}
