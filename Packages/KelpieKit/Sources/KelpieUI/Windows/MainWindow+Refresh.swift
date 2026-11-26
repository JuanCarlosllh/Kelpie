import KelpieCore

extension MainWindow {
    /// A command refreshes at once, so its reply and the next `state` show the result.
    func sync(_ trigger: RefreshTrigger = .command) {
        refresh.ask(trigger)
        if trigger == .command { folders.forget() }
        refreshNow()
    }

    func scheduleSync(_ trigger: RefreshTrigger) {
        refresh.schedule(trigger)
    }

    func refreshNow() {
        refresh.began()
        defer { refresh.ended() }
        let interval = Log.signposts.beginInterval("refresh")
        defer { Log.signposts.endInterval("refresh", interval) }
        activity.forgetSeen(in: workspace)
        followHistory()
        let layout = workspace.layout(of: workspace.selected)
        let keepsSidebarFocus = model.sidebarHasFocus && workspace.selected != model.selected
        stack.show(
            layout, views: tabs.views(of: layout.terminals), takesFocus: !keepsSidebarFocus && !controlPanel.isShown, column: workerColumn(),
            covers: coversOrchestrator, strips: workspace.selected != .orchestrator, conversations: paneConversations(in: layout),
            starting: terminals.blankTerminals,
        )
        syncConversations()
        if !controlPanel.isShown { window.show(WindowTitle(of: workspace.selected, in: workspace)) }
        model.set(\.projects, to: workspace.projects)
        model.set(\.selected, to: workspace.selected)
        model.set(\.missing, to: Set(workspace.projects.filter { !folders.exists($0.folder) }.map(\.id)))
        model.set(\.repositories, to: repositoryRows())
        model.set(\.companions, to: companionLines())
        model.set(\.companionHomes, to: companionHomes())
        model.set(\.conversationJira, to: conversationJira)
        model.set(\.conversationGitHub, to: pullRequestTasks.links.items)
        updatePullRequestPanel()
        updateSourceControlPanel()
        updateIssuePanel()
        syncExtensions()
        model.set(\.busy, to: worktreeTasks.busy)
        syncAgents()
        syncControlPanel()
        showFiles()
        model.set(\.panes, to: layout.panes.reduce(into: [:]) { strips, pane in
            strips[pane.id] = PaneStrip(tabs: pane.tabs.map(tab), selected: pane.selected, isFocused: pane.id == layout.focused)
        })
        saveLayout()
    }
}
