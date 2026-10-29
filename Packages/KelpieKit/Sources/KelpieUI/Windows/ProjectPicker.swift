import AppKit

@MainActor
enum ProjectPicker {
    static func choose(in window: NSWindow) async -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Project"
        guard await panel.beginSheetModal(for: window) == .OK else { return nil }
        return panel.url?.path
    }
}
