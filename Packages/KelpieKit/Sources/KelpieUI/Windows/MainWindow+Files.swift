import AppKit
import KelpieCore
import KelpieEditor

extension MainWindow: FileListConfiguring {
    private static let noFolder = "the Scratchpad has no folder"
    private static let rowLimit = 1000

    public func apply(_ visibility: FileVisibility) {
        model.fileVisibility = visibility
        model.files.show(visibility)
        fileTasks.filter(model.fileFilter.query, root: model.files.root, visibility: visibility)
    }

    /// The Files section shows the folder of the selected space. The Scratchpad has none.
    func showFiles() {
        let root = workspace.selected == .scratchpad ? nil : workspace.startFolder(of: workspace.selected, home: home)
        guard root != model.files.root else { return }
        model.files.show(root: root)
        if let root { load(root) }
        fileTasks.filter(model.fileFilter.query, root: root, visibility: model.fileVisibility)
    }

    func filterFiles(_ query: String) throws(CommandError) {
        guard let root = model.files.root else { throw .invalidArguments(Self.noFolder) }
        fileTasks.filter(query, root: root, visibility: model.fileVisibility)
    }

    func refreshFiles() throws(CommandError) {
        guard let root = model.files.root else { throw .invalidArguments(Self.noFolder) }
        for folder in model.files.loadedFolders {
            load(folder)
        }
        fileTasks.filter(model.fileFilter.query, root: root, visibility: model.fileVisibility, rereading: true)
    }

    func showFilesInFinder(_ request: FilesShowInFinderRequest) throws(CommandError) {
        let root = try filesRoot()
        if let path = request.path {
            NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)])
        } else {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: root)
        }
    }

    func openFiles(with request: FilesOpenWithRequest) async throws {
        guard let installed = InstalledEditors.current().first(where: { $0.id == request.editor.id }) else {
            throw CommandError.invalidArguments("\(request.editor.name) is not installed")
        }
        _ = try await NSWorkspace.shared.open(
            [URL(filePath: request.path)],
            withApplicationAt: installed.application,
            configuration: NSWorkspace.OpenConfiguration(),
        )
    }

    func filesRoot() throws(CommandError) -> String {
        guard let root = model.files.root else { throw .invalidArguments(Self.noFolder) }
        return root
    }

    func copyFile(_ request: FilesCopyRequest) {
        FilesPasteboard.copy(file: request.path, to: .general)
    }

    func copyFilePath(_ request: FilesCopyPathRequest) {
        FilesPasteboard.copy(text: request.text, to: .general)
    }

    func trashFile(_ request: FilesTrashRequest) async throws {
        try await disk.trash(request.path)
        rereadFolders(holding: [request.path])
    }

    func duplicateFile(_ request: FilesDuplicateRequest) async throws -> String {
        let copy = try await disk.duplicate(request.path)
        rereadFolders(holding: [copy])
        return copy
    }

    func renameFile(_ request: FilesRenameRequest) async throws -> String {
        let renamed = try await disk.rename(request.path, to: request.name)
        window.contentView.flatMap(FileOutlineView.find(in:))?.coordinator?.followRename(of: request.path, to: renamed)
        rereadFolders(holding: [request.path, renamed])
        return renamed
    }

    func newEntry(_ request: FilesNewRequest, isFolder: Bool) async throws -> String {
        let path = try await isFolder ? disk.createFolder(in: request.folder) : disk.createFile(in: request.folder)
        expandFolders(down: request.folder)
        rereadFolders(holding: [path])
        return path
    }

    /// The menu names the entry in the tree, where filter results would hide it.
    func createEntry(_ command: CommandDescriptor, _ arguments: [String: String]) async -> String? {
        do {
            guard case let .path(path) = try await registry.run(command.id, arguments: arguments) else { return nil }
            try filterFiles("")
            return path
        } catch {
            Log.commands.error("\(command.id.rawValue, privacy: .public) failed from the file list: \(String(describing: error), privacy: .public)")
            present(error, from: command)
            return nil
        }
    }

    private func expandFolders(down folder: String) {
        guard let root = model.files.root, folder.hasPrefix(root + "/") else { return }
        expandFolders(down: (folder as NSString).deletingLastPathComponent)
        expandFolder(folder)
    }

    /// Nothing watches the disk, so a change reads again the folders it touched and the filter listing.
    func rereadFolders(holding paths: [String]) {
        guard let root = model.files.root else { return }
        for folder in Set(paths.map { ($0 as NSString).deletingLastPathComponent }) {
            load(folder)
        }
        fileTasks.filter(model.fileFilter.query, root: root, visibility: model.fileVisibility, rereading: true)
    }

    func focusFileList() {
        guard let outline = window.contentView.flatMap(FileOutlineView.find(in:)) else { return }
        window.makeFirstResponder(outline)
        if outline.selectedRow < 0 { outline.selectFirstFile() }
    }

    func filesPanel() -> FilesPanelSnapshot {
        let filter = model.fileFilter
        return FilesPanelSnapshot(
            root: model.files.root,
            query: filter.query,
            isListing: filter.isListing,
            rows: (filter.results ?? model.files).rows(limit: Self.rowLimit),
            matchCount: filter.results.map { _ in filter.total },
            editors: model.editors.map(\.id),
        )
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
        run(MarkdownLink.isMarkdown(path) ? .openMarkdown : .openFile, ["path": path])
    }

    private func load(_ folder: String) {
        Task {
            let entries = await fileTasks.folders.entries(of: folder)
            model.files.load(entries, in: folder)
        }
    }
}
