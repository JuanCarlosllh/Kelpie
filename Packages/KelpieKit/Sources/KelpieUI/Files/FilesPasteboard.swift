import AppKit

@MainActor
enum FilesPasteboard {
    static func copy(file path: String, to board: NSPasteboard) {
        board.clearContents()
        board.writeObjects([URL(filePath: path) as NSURL])
    }

    static func copy(text: String, to board: NSPasteboard) {
        board.clearContents()
        board.setString(text, forType: .string)
    }
}
