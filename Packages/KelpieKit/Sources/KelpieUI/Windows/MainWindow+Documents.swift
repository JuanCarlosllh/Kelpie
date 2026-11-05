import KelpieCore

extension MainWindow {
    /// A kind this build does not know, such as one a newer build saved, is dropped.
    static func restoring(
        _ layout: SavedLayout?,
        sessions: any SessionHosting,
        projects: [Project],
        home: String,
        kinds: [any DocumentKind],
    ) -> LayoutRestore? {
        layout?.restoring(
            running: sessions.running(),
            projects: projects,
            home: home,
            documentExists: { document in kinds.contains { $0.kind == document.kind && $0.exists(document.location) } },
            folderExists: Folder.exists,
        )
    }

    func restore(_ document: SavedDocument, scrollingTo file: String?) {
        guard let kind = documentKinds.first(where: { $0.kind == document.kind }) else { return workspace.detach(document.id) }
        do {
            let content = try kind.open(document.location) { [weak self] in self?.sync() }
            content.apply(model.editorStyle)
            stack.add(content.view)
            tabs.add(content, as: document.id)
            content.attach(as: document.id) { [weak self] descriptor, arguments in self?.run(descriptor, arguments) }
            if let browser = content as? BrowserContent { wire(browser, as: document.id) }
            if let review = content as? DiffContent {
                review.apply(model.diffOptions)
                review.show(model.diffLayout)
                if let file { review.scroll(to: file) }
            }
        } catch {
            let kind = document.kind.rawValue
            let id = document.id.rawValue
            Log.layout.error("\(kind, privacy: .public) tab \(id, privacy: .public) was not restored: \(String(describing: error), privacy: .public)")
            workspace.detach(document.id)
        }
    }

    func openFile(_ request: FileOpenRequest) throws {
        try openDocument(.file, at: request.path, pane: request.pane)
    }

    /// One tab per kind and file: opening it again selects that tab wherever it is, and ignores `pane`.
    @discardableResult
    func openDocument(_ kind: TabKind, at path: String, pane: PaneID?) throws -> TabID {
        if let id = workspace.tab(kind, at: path) {
            try select(terminal: id)
            return id
        }
        let space = try pane.map { pane throws(CommandError) in
            guard let space = workspace.space(of: pane) else { throw .invalidArguments("no pane \(pane.rawValue)") }
            return space
        } ?? workspace.space(containing: path)
        guard !workspace.isDeleting(space) else { throw TerminalError.worktreeDeleting }
        guard let opener = documentKinds.first(where: { $0.kind == kind }) else {
            throw CommandError.invalidArguments("this build cannot open \(kind.rawValue) tabs")
        }
        let content = try opener.open(path) { [weak self] in self?.sync() }
        content.apply(model.editorStyle)
        let id = workspace.newDocument(kind, at: path)
        if let pane {
            do { try workspace.open(id, in: pane) } catch {
                workspace.detach(id)
                throw error
            }
        } else {
            workspace.attach(id, to: space)
        }
        stack.add(content.view)
        tabs.add(content, as: id)
        content.attach(as: id) { [weak self] descriptor, arguments in self?.run(descriptor, arguments) }
        try select(terminal: id)
        return id
    }

    func saveFile(_ id: TabID?) throws {
        let id = try resolve(id)
        guard let file = tabs.content(of: id) as? FileContent else { throw CommandError.invalidArguments("tab \(id.rawValue) is not a file") }
        try file.save()
    }

    /// Command-S in a terminal does nothing, instead of an alert that it is not a file.
    public func saveFromMenu() {
        guard workspace.focusedTerminal.flatMap(tabs.content(of:)) is FileContent else { return }
        run(.saveFile)
    }

    func documentSnapshots(in space: Space, focused: TabID?) -> [DocumentSnapshot] {
        let layout = workspace.layout(of: space)
        return layout.terminals.compactMap { id -> DocumentSnapshot? in
            guard let document = workspace.document(id), let look = tabs.look(of: id) else { return nil }
            let review = tabs.content(of: id) as? DiffContent
            let browser = tabs.content(of: id) as? BrowserContent
            return DocumentSnapshot(
                id: id,
                kind: document.kind,
                location: document.location,
                title: look.title,
                isEdited: look.isEdited,
                isFocused: id == focused,
                pane: layout.pane(of: id)?.id,
                project: workspace.project(of: space),
                worktree: space.worktreePath,
                isPreview: document.isPreview,
                scope: review?.target.scope.name,
                files: review?.paths,
                topFile: review?.topFile,
                layout: review?.layout.rawValue,
                topHeading: (tabs.content(of: id) as? MarkdownContent)?.topHeading,
                isLoading: browser?.isLoading,
                canGoBack: browser?.webView.canGoBack,
                canGoForward: browser?.webView.canGoForward,
                inspector: browser?.inspector.rawValue,
                problem: browser?.problem,
            )
        }
    }
}
