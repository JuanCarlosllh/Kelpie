import KelpieCore

extension MainWindow: ReviewConfiguring {
    /// Every open review follows, in every space.
    public func apply(_ layout: DiffLayout) {
        model.diffLayout = layout
        for review in tabs.all(DiffContent.self) {
            review.show(layout)
        }
    }

    /// Every open review reads again with the new options.
    public func apply(_ options: DiffOptions) {
        guard options != model.diffOptions else { return }
        model.diffOptions = options
        for review in tabs.all(DiffContent.self) {
            review.apply(options)
        }
    }
}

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
            (tabs.content(of: open) as? DiffContent)?.scroll(to: file)
        } else if request.isPreview, let preview = workspace.preview(of: .diff, in: space), let content = tabs.content(of: preview) as? DiffContent {
            workspace.retarget(preview, to: location)
            content.retarget(target, file: file)
            try workspace.reveal(preview)
        } else {
            try openDiffTab(at: location, in: space, preview: request.isPreview).scroll(to: file)
        }
        sync()
    }

    func keepDiff(_ id: TabID?) throws {
        let id = try resolve(id)
        guard workspace.document(id)?.kind == .diff else { throw CommandError.invalidArguments("tab \(id.rawValue) is not a diff") }
        workspace.keep(id)
        sync()
    }

    /// Scrolls the review to the next or the previous file, and stops at either end.
    func stepDiff(_ id: TabID?, by offset: Int) throws {
        let id = try resolve(id)
        guard let content = tabs.content(of: id) as? DiffContent else { throw CommandError.invalidArguments("tab \(id.rawValue) is not a diff") }
        content.step(by: offset)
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
        guard let content = try kind.open(location, lookChanged: { [weak self] in self?.scheduleSync(.tab) }) as? DiffContent else {
            throw CommandError.invalidArguments("\(location) is not a diff")
        }
        content.apply(model.editorStyle)
        content.apply(model.diffOptions)
        content.show(model.diffLayout)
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
}

private extension DiffScope {
    var isLive: Bool {
        if case .commit = self { return false }
        return true
    }
}
