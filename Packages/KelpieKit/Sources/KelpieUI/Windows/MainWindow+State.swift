import KelpieCore

extension MainWindow {
    /// The orchestrator, the Scratchpad, then each project with the worktree spaces it owns.
    var allSpaces: [Space] {
        [Space.orchestrator, .scratchpad] + workspace.projects.flatMap { project in
            [Space.project(project.id)] + ownedWorktrees(of: project.id).map { Space.worktree($0.path) }
        }
    }

    public var isVisible: Bool {
        window.isVisible
    }

    public func snapshot() -> AppSnapshot {
        refresh.flush()
        folders.forget()
        let focused = workspace.focusedTerminal
        let spaces = allSpaces
        let windows = window.isVisible
            ? [WindowSnapshot(
                number: window.windowNumber,
                title: window.title,
                subtitle: window.subtitle,
                isKey: window.isKeyWindow,
                frame: window.frame,
                isSidebarVisible: model.isSidebarVisible,
                isSidebarFocused: model.sidebarHasFocus,
                projectOrder: model.projectOrder,
                groupBy: model.groupBy,
                sidebarGroups: model.sidebarGroups,
                sidebarSearch: model.activeSidebarSearch?.query,
                isInspectorVisible: model.isInspectorPresented,
                inspectorSection: model.inspectorSection,
                canGoBack: history.canGoBack,
                canGoForward: history.canGoForward,
                pullRequestCard: model.pullRequestCard.snapshot,
                pullRequestPanel: model.shownInspectorSection == .pullRequest ? model.pullRequestPanel.snapshot(of: workspace.selected) : nil,
                sourceControlPanel: model.shownInspectorSection == .sourceControl ? model.sourceControlPanel.snapshot(of: workspace.selected) : nil,
                filesPanel: model.shownInspectorSection == .files ? filesPanel() : nil,
                issuePanel: model.shownInspectorSection == .issue ? model.issuePanel.snapshot(of: workspace.selected) : nil,
                controlPanel: controlPanelSnapshot(),
            )]
            : []
        var snapshot = AppSnapshot(
            version: version,
            windows: windows,
            projects: workspace.projects,
            selectedProject: workspace.project(of: workspace.selected),
            selectedWorktree: workspace.selected.worktreePath,
            terminals: spaces.flatMap { terminalSnapshots(in: $0, focused: focused) },
            documents: spaces.flatMap { documentSnapshots(in: $0, focused: focused) },
            layouts: spaces.map { LayoutSnapshot(space: $0, project: workspace.project(of: $0), layout: workspace.layout(of: $0)) },
            worktrees: workspace.projects.flatMap(worktreeSnapshots),
        )
        let host = try? extensionHost()
        snapshot.extensions = host?.snapshots()
        snapshot.extensionPopup = host?.popup?.snapshot
        snapshot.claudeUsage = claudeUsage.snapshot(popover: usagePopover.window)
        snapshot.orchestrator = orchestratorSnapshot()
        let companions = workspace.companionSnapshots()
        snapshot.companions = companions.isEmpty ? nil : companions
        return snapshot
    }

    private func terminalSnapshots(in space: Space, focused: TerminalID?) -> [TerminalSnapshot] {
        let layout = workspace.layout(of: space)
        return layout.terminals.compactMap { id -> TerminalSnapshot? in
            guard let status = terminals.status(of: id) else { return nil }
            var snapshot = TerminalSnapshot(
                id: id,
                project: workspace.project(of: space),
                title: status.title,
                workingDirectory: status.workingDirectory,
                exitCode: status.exitCode,
                isFocused: id == focused,
                hasActivity: activity.terminals.contains(id),
                pane: layout.pane(of: id)?.id,
                worktree: space.worktreePath,
                session: workspace.session(of: id),
                agent: agents.live[id],
                foreground: foregrounds.names[id],
            )
            snapshot.view = shows(id)
            if snapshot.view == .conversation {
                let conversation = orchestratorTerminals().contains(id) ? model.orchestratorConversation : model.conversations[id]
                snapshot.conversationItems = conversation?.items?.count
            }
            return snapshot
        }
    }

    private func worktreeSnapshots(of project: Project) -> [WorktreeSnapshot] {
        let base = workspace.base(of: project.id)
        let found = pullRequestTasks.pullRequests(of: project.id)
        return ((base.map { [$0] } ?? []) + ownedWorktrees(of: project.id)).map { worktree in
            WorktreeSnapshot(
                project: project.id,
                worktree: worktree,
                isBase: worktree == base,
                isMissing: isMissing(worktree),
                isDeleting: workspace.isDeleting(.worktree(worktree.path)),
                pullRequest: worktree.branch.flatMap { found[$0] },
                jiraIssue: jiraIssue(of: worktree),
            )
        }
    }

    func repositoryRows() -> [ProjectID: RepositoryRows] {
        workspace.projects.reduce(into: [:]) { rows, project in
            guard let base = workspace.base(of: project.id) else { return }
            let found = pullRequestTasks.pullRequests(of: project.id)
            let worktrees = ownedWorktrees(of: project.id).map { worktree in
                WorktreeRow(
                    worktree,
                    isMissing: isMissing(worktree),
                    isDeleting: workspace.isDeleting(.worktree(worktree.path)),
                    pullRequests: found,
                    jiraIssues: jiraRowIssue(forBranch:),
                )
            }
            rows[project.id] = RepositoryRows(base: base, worktrees: worktrees, pullRequests: found, jiraIssues: jiraRowIssue(forBranch:))
        }
    }

    /// Two projects of one repository can list the same worktree, and its space belongs to only one of them.
    func ownedWorktrees(of id: ProjectID) -> [Worktree] {
        let owned = ownedWorktrees ?? workspace.ownedWorktrees()
        ownedWorktrees = owned
        return owned[id] ?? []
    }

    func isMissing(_ worktree: Worktree) -> Bool {
        worktree.isPrunable || !folders.exists(worktree.path)
    }
}
