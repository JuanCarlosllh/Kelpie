import AppKit
import KelpieCore
import KelpieEditor

extension MainWindow: FileListConfiguring {
    public func apply(_ visibility: FileVisibility) {
        model.fileVisibility = visibility
        model.files.show(visibility)
    }

    /// The Files section shows the folder of the selected space. The Scratchpad has none.
    func showFiles() {
        let root = workspace.selected == .scratchpad ? nil : workspace.startFolder(of: workspace.selected, home: home)
        guard root != model.files.root else { return }
        model.files.show(root: root)
        if let root { load(root) }
    }

    func expandFolder(_ path: String) {
        if model.files.expand(path) { load(path) }
    }

    func collapseFolder(_ path: String) {
        model.files.collapse(path)
    }

    /// Only a click sends a binary to its default app. Over the socket, file.open refuses it.
    func openFromTree(_ path: String) {
        guard !TextFile.isBinary(path) else {
            NSWorkspace.shared.open(URL(filePath: path))
            return
        }
        run(.openFile, ["path": path])
    }

    private func load(_ folder: String) {
        Task {
            let entries = await folders.entries(of: folder)
            model.files.load(entries, in: folder)
        }
    }
}
