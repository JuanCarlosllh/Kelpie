import KelpieCore

extension MainWindow {
    /// An open review of the target is selected and shows the file. A preview is retargeted.
    /// Otherwise a tab opens in the review pane. The keys stay where they are.
    func openDiff(_ request: DiffOpenRequest) throws {
        let destination = try request.target(in: workspace)
        let (space, target, file) = (destination.space, destination.target, destination.file)
        guard !workspace.isDeleting(space) else { throw TerminalError.worktreeDeleting }
        if workspace.selected != space { try workspace.select(space) }
        let location = target.location
        if let open = workspace.tab(.diff, at: location) {
            if !request.isPreview { workspace.keep(open) }
            try workspace.reveal(open)
            (tabs.content(of: open) as? DiffContent)?.show(file: file)
        } else if request.isPreview, let preview = workspace.preview(of: .diff, in: space), let content = tabs.content(of: preview) as? DiffContent {
            workspace.retarget(preview, to: location)
            content.retarget(target, file: file)
            try workspace.reveal(preview)
        } else {
            try openDiffTab(at: location, in: space, preview: request.isPreview).show(file: file)
        }
        sync()
    }

    func keepDiff(_ id: TabID?) throws {
        let id = try resolve(id)
        guard workspace.document(id)?.kind == .diff else { throw CommandError.invalidArguments("tab \(id.rawValue) is not a diff") }
        workspace.keep(id)
        sync()
    }

    /// Walks the files of the tab's scope as the section last read them, in the same tab, and stops at either end.
    func stepDiff(_ id: TabID?, by offset: Int) throws {
        let id = try resolve(id)
        guard let content = tabs.content(of: id) as? DiffContent, let space = workspace.space(of: id) else {
            throw CommandError.invalidArguments("tab \(id.rawValue) is not a diff")
        }
        let files = diffFiles(of: content.target.scope, in: space)
        guard let file = content.file, let index = files.firstIndex(of: file), files.indices.contains(index + offset) else { return }
        content.show(file: files[index + offset])
        sync()
    }

    /// After each read of a space, its uncommitted and branch diffs read again, and its files their base. A commit never changes.
    func refreshTabs(in space: Space) {
        for id in workspace.layout(of: space).terminals {
            if let content = tabs.content(of: id) as? DiffContent, content.target.scope.isLive { content.reload() }
            (tabs.content(of: id) as? FileContent)?.refreshBase()
        }
    }

    func hasDiffs(in space: Space) -> Bool {
        workspace.layout(of: space).terminals.contains { workspace.document($0)?.kind == .diff }
    }

    private func openDiffTab(at location: String, in space: Space, preview: Bool) throws -> DiffContent {
        guard let kind = documentKinds.first(where: { $0.kind == .diff }) else { throw CommandError.invalidArguments("this build cannot show diffs") }
        guard let content = try kind.open(location, lookChanged: { [weak self] in self?.sync() }) as? DiffContent else {
            throw CommandError.invalidArguments("\(location) is not a diff")
        }
        let id = workspace.newDocument(.diff, at: location, isPreview: preview)
        do {
            try workspace.openForReview(id, in: space)
        } catch {
            workspace.detach(id)
            throw error
        }
        stack.add(content.view)
        tabs.add(content, as: id)
        content.attach(as: id) { [weak self] descriptor, arguments in self?.run(descriptor, arguments) }
        return content
    }

    private func diffFiles(of scope: DiffScope, in space: Space) -> [String] {
        guard let changes = sourceControlTasks.refresh.changes[space] else { return [] }
        switch scope {
        case .uncommitted: return changes.uncommitted.map(\.path)
        case .branch: return changes.branchFiles.map(\.path)
        case let .commit(hash): return changes.commits.first { $0.hash.hasPrefix(hash) }?.files.map(\.path) ?? []
        }
    }
}

private extension DiffScope {
    var isLive: Bool {
        if case .commit = self { return false }
        return true
    }
}
