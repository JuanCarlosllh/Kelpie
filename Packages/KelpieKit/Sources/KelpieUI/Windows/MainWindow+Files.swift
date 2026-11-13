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
        try fileTasks.filter(query, root: filesRoot(), visibility: model.fileVisibility)
    }

    func refreshFiles() throws(CommandError) {
        try reread(model.files.loadedFolders, in: filesRoot())
    }

    func showFilesInFinder(_ request: FilesShowInFinderRequest) throws(CommandError) {
        let root = try filesRoot()
        if !request.paths.isEmpty {
            NSWorkspace.shared.activateFileViewerSelecting(request.paths.map { URL(filePath: $0) })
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
        FilesPasteboard.copy(files: request.paths, to: .general)
    }

    func copyFilePath(_ request: FilesCopyPathRequest) {
        FilesPasteboard.copy(text: request.text, to: .general)
    }

    func trashFiles(_ request: FilesTrashRequest) async throws {
        var trashed: [String] = []
        defer { rereadFolders(holding: trashed) }
        for path in request.paths {
            try await disk.trash(path)
            trashed.append(path)
        }
    }

    func duplicateFiles(_ request: FilesDuplicateRequest) async throws -> [String] {
        var copies: [String] = []
        defer { rereadFolders(holding: copies) }
        for path in request.paths {
            try await copies.append(disk.duplicate(path))
        }
        return copies
    }

    func renameFile(_ request: FilesRenameRequest) async throws -> String {
        let renamed = try await disk.rename(request.path, to: request.name)
        fileOutline?.coordinator?.followRename(of: request.path, to: renamed)
        rereadFolders(holding: [request.path, renamed])
        return renamed
    }

    func moveFiles(_ request: FilesMoveRequest) async throws -> [String] {
        let moved: [String]
        do throws(FileChangeError) {
            moved = request.moving.isEmpty ? [] : try await disk.move(request.moving, into: request.folder)
        } catch {
            if case let .partlyMoved(done, _) = error { rereadFolders(holding: request.moving + done) }
            throw error
        }
        let paths = request.answer(moved: moved)
        expandFolders(down: request.folder)
        rereadFolders(holding: request.moving + moved)
        fileOutline?.coordinator?.selectMovedRows(paths)
        return paths
    }

    func newEntry(_ request: FilesNewRequest, isFolder: Bool) async throws -> String {
        let path = try await isFolder ? disk.createFolder(in: request.folder) : disk.createFile(in: request.folder)
        expandFolders(down: request.folder)
        rereadFolders(holding: [path])
        return path
    }

    func createEntry(_ command: CommandDescriptor, _ arguments: [String: String]) async -> String? {
        guard case let .path(path) = await answer(command, arguments) else { return nil }
        return path
    }

    private func expandFolders(down folder: String) {
        guard let root = model.files.root, folder.hasPrefix(root + "/") else { return }
        expandFolders(down: (folder as NSString).deletingLastPathComponent)
        expandFolder(folder)
    }

    /// Nothing watches the disk, so a change reads again the folders it touched and the filter listing.
    func rereadFolders(holding paths: [String]) {
        guard let root = model.files.root, !paths.isEmpty else { return }
        reread(Set(paths.map { ($0 as NSString).deletingLastPathComponent }), in: root)
    }

    private func reread(_ folders: some Sequence<String>, in root: String) {
        for folder in folders {
            load(folder)
        }
        fileTasks.filter(model.fileFilter.query, root: root, visibility: model.fileVisibility, rereading: true)
    }

    private var fileOutline: FileOutlineView? {
        window.contentView.flatMap(FileOutlineView.find(in:))
    }

    func focusFileList() {
        guard let outline = fileOutline else { return }
        window.makeFirstResponder(outline)
        if outline.selectedRow < 0 { outline.selectFirstFile() }
    }

    func filesPanel() -> FilesPanelSnapshot {
        let filter = model.fileFilter
        let shown = filter.results ?? model.files
        return FilesPanelSnapshot(
            root: model.files.root,
            query: filter.query,
            isListing: filter.isListing,
            rows: shown.rows(limit: Self.rowLimit),
            selected: shown.rows(of: fileOutline?.coordinator?.selectedEntries ?? []),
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
