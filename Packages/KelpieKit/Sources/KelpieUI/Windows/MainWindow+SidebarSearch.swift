import KelpieCore

extension MainWindow {
    func searchSidebar(_ request: SidebarSearchRequest) {
        if !model.isSidebarVisible { toggleSidebar() }
        if !model.showsSidebarSearchSetting { model.isSidebarSearchSummoned = true }
        if let query = request.query {
            model.sidebarSearch = SidebarSearch(query)
        } else {
            model.sidebarSearchFocusRequest += 1
        }
        sync()
    }

    /// Typing filters at once, so it skips the registry, as the Files filter does.
    func typeSidebarSearch(_ query: String) {
        model.sidebarSearch = SidebarSearch(query)
        sync()
    }
}

extension MainWindow: SidebarSearchConfiguring {
    public func apply(_ visibility: SidebarSearchVisibility) {
        model.showsSidebarSearchSetting = visibility.isShown
        if !model.isSidebarSearchShown { model.sidebarSearch = SidebarSearch("") }
        sync()
    }
}

extension WorkspaceModel {
    /// Nil for a blank query, so the sidebar shows its usual rows while the field is empty.
    var activeSidebarSearch: SidebarSearch? {
        sidebarSearch.isEmpty ? nil : sidebarSearch
    }

    var isSidebarSearchShown: Bool {
        showsSidebarSearchSetting || isSidebarSearchSummoned
    }

    /// Escape in an empty field gives the keys back, and hides a field that the setting keeps hidden.
    func leaveSidebarSearch() {
        focusTerminal()
        guard isSidebarSearchSummoned else { return }
        isSidebarSearchSummoned = false
        sidebarSearch = SidebarSearch("")
        window?.sync()
    }

    func typeSidebarSearch(_ query: String) {
        window?.typeSidebarSearch(query)
    }

    /// The fixed rows above the projects that the search leaves, each matching on its title.
    var fixedRows: [FixedSidebarRow] {
        FixedSidebarRow.all.filter { activeSidebarSearch?.matches([$0.title]) ?? true }
    }

    func showsFixedRow(_ id: String) -> Bool {
        fixedRows.contains { $0.id == id }
    }

    /// Down or Return in the field selects the first match and hands the keys to the list, as Mail's search does.
    func enterSidebarSearchResults() {
        let rows = SidebarRow.rows(for: self, collapsed: collapsed, openDetached: openDetached)
        if fixedRows.first?.space == nil, !fixedRows.isEmpty {
            sidebarFocusRequested = true
            return run(.showControlPanel)
        }
        guard let space = SidebarRow.stops(in: rows, fixed: fixedStops).first?.space else { return }
        sidebarFocusRequested = true
        Task { @MainActor in run(.selectSpace, ["space": space.argument]) }
    }

    var fixedStops: [(id: String, space: Space)] {
        fixedRows.compactMap { row in row.space.map { (row.id, $0) } }
    }

    /// The words a row matches on: what it shows, plus the pull request and Jira issue that its badges stand for.
    func searchTexts(of row: SidebarRow) -> [String] {
        let pullRequest = row.pullRequest.map { ["#\($0.number)", $0.title, $0.status.label] } ?? []
        let issue = row.jiraIssue.map { [$0.issue.key.rawValue, $0.issue.summary] } ?? []
        let companions = row.space.flatMap { companions[$0] }?.flatMap { [$0.project, $0.checkout].compactMap(\.self) } ?? []
        switch row {
        case let .project(project, _), let .header(project, _, _):
            return [project.name]
        case let .base(project, label, _, _):
            return [project.name, label] + pullRequest + issue + companions
        case let .worktree(worktree):
            return [projectName(of: .worktree(worktree.path)), worktree.name, worktree.detail].compactMap(\.self) + pullRequest + issue + companions
        case .detached, .group:
            return []
        }
    }
}

struct FixedSidebarRow {
    static let all = [
        FixedSidebarRow(id: SidebarRow.controlPanelID, space: nil, title: CommandDescriptor.showControlPanel.title),
        FixedSidebarRow(id: SidebarRow.orchestratorID, space: .orchestrator, title: "Orchestrator"),
        FixedSidebarRow(id: SidebarRow.scratchpadID, space: .scratchpad, title: "Scratchpad"),
    ]

    let id: String
    let space: Space?
    let title: String
}
