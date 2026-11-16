import AppKit

@MainActor
enum FilesPasteboard {
    static func copy(files paths: [String], to board: NSPasteboard) {
        board.clearContents()
        board.writeObjects(paths.map { URL(filePath: $0) as NSURL })
    }

    static func copy(text: String, to board: NSPasteboard) {
        board.clearContents()
        board.setString(text, forType: .string)
    }
}
