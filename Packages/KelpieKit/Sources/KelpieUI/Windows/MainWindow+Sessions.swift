import AppKit
import KelpieCore

extension MainWindow {
    static let layoutSaveDelay: Duration = .milliseconds(500)

    /// Opens a relay for every saved tab. A host that runs is joined. A host that is gone gets its agent resumed, or a login shell in the saved folder.
    public func restore() async {
        window.contentView?.layoutSubtreeIfNeeded()
        let scrolls = workspace.migrateReviews()
        let orchestratorTabs = workspace.terminals(in: .orchestrator)
        if let kept = orchestratorTabs.first(where: { restoredTerminals[$0]?.agent != nil }) ?? orchestratorTabs.first {
            workspace.keepOnlyOrchestrator(kept)
        }
        for space in allSpaces {
            let layout = workspace.layout(of: space)
            for pane in layout.panes {
                for id in pane.tabs {
                    if let document = workspace.document(id) {
                        restore(document, scrollingTo: scrolls[id])
                    } else {
                        await restore(id, pane: pane.id, layout: layout, space: space)
                    }
                }
            }
        }
        restoredTerminals = [:]
        forgetGoneWorkers()
        sync()
        saveLayout(now: true)
        if workspace.selected == .orchestrator {
            do { try await startOrchestrator() } catch { Log.orchestrator.error("orchestrator not started: \(String(describing: error), privacy: .public)") }
        }
    }

    private func restore(_ id: TerminalID, pane: PaneID, layout: PaneLayout, space: Space) async {
        guard let session = workspace.session(of: id) else { return workspace.detach(id) }
        let saved = restoredTerminals[id]
        let folder = saved.flatMap { Folder.exists($0.folder) ? $0.folder : nil } ?? workspace.startFolder(of: space, home: home)
        let prompt = space == .orchestrator ? OrchestratorResume.prompt : nil
        let launch = saved?.agent.flatMap { resuming($0, folder: folder, prompt: prompt) } ?? TerminalLaunch(
            command: nil,
            workingDirectory: folder,
            environment: [:],
        )
        let relay = sessions.relay(reachingOrchestrator(launch, in: space), session: session)
        do {
            let view = try await terminals.open(relay, id: id, title: saved?.title ?? "Terminal", frame: stack.frame(for: pane, in: layout))
            stack.add(view)
            tabs.add(TerminalContent(id: id, view: view, terminals: terminals), as: id)
            watchSession(id)
        } catch {
            Log.sessions.error("terminal \(id.rawValue, privacy: .public) was not restored: \(String(describing: error), privacy: .public)")
            workspace.detach(id)
        }
    }

    /// A resumed agent works in the folder it starts in, so it starts in its own project folder while that exists.
    private func resuming(_ agent: SavedAgent, folder: String, prompt: String?) -> TerminalLaunch? {
        guard let command = agentIntegrations.first(where: { $0.kind == agent.kind })?.resumeCommand(agent, prompt: prompt) else { return nil }
        return TerminalLaunch.resuming(command, in: agent.folder.flatMap { Folder.exists($0) ? $0 : nil } ?? folder)
    }

    /// Terminal, session and tab changes are written at once. Focus, size and title changes wait half a second.
    func saveLayout(now: Bool = false) {
        let layout = currentLayout()
        guard layout != lastSavedLayout else { return }
        if now || lastSavedLayout.map({ layout.needsImmediateSave(from: $0) }) ?? true {
            layoutSaveTask?.cancel()
            layoutSaveTask = nil
            write(layout)
            return
        }
        guard layoutSaveTask == nil else { return }
        layoutSaveTask = Task { [weak self] in
            try? await Task.sleep(for: Self.layoutSaveDelay)
            guard let self, !Task.isCancelled else { return }
            layoutSaveTask = nil
            flushLayout()
        }
    }

    func flushLayout() {
        layoutSaveTask?.cancel()
        layoutSaveTask = nil
        let layout = currentLayout()
        guard layout != lastSavedLayout else { return }
        write(layout)
    }

    private func currentLayout() -> SavedLayout {
        var layout = workspace.layout { id in
            let status = terminals.status(of: id)
            let saved = restoredTerminals[id]
            return TerminalDetails(
                folder: status?.workingDirectory ?? saved?.folder ?? home,
                title: status?.title ?? saved?.title ?? "Terminal",
                hasExited: status?.exitCode != nil,
                agent: agents.resumable[id],
                view: tabModes.choice(of: id) == .conversation ? .conversation : nil,
            )
        }
        layout.sidebarWidth = model.sidebarWidth
        layout.workerColumnWidth = model.workerColumnWidth
        layout.previewedWorker = model.previewedWorker
        layout.projectOrder = model.projectOrder
        layout.groupBy = model.groupBy
        let closed = model.closedCompanions.filter { home in workspace.companionLinks.contains { $0.home == home } }
        layout.closedCompanions = closed.isEmpty ? nil : closed.sorted()
        return layout
    }

    private func write(_ layout: SavedLayout) {
        do {
            try layoutStore.save(layout)
            lastSavedLayout = layout
        } catch {
            Log.layout.error("layout not saved: \(String(describing: error), privacy: .public)")
        }
    }
}

extension MainWindow {
    /// The layout is saved before the host ends, so a crash in between never loses a tab that still runs.
    func end(_ id: TerminalID) {
        let session = workspace.session(of: id)
        forgetSession(id)
        tabModes.forget(id)
        model.conversations[id] = nil
        workspace.detach(id)
        saveLayout(now: true)
        if let session { orchestration?.remove(session, of: id, as: .ended) }
        tabs.end(id)
        if let session { sessions.end(session) }
    }

    /// The tab is placed and saved before the relay starts, so no host can run that the layout does not know.
    /// A tab asked for in the orchestrator's space starts in the Scratchpad, which then shows it. Only `orchestrator` starts there.
    func start(
        _ launch: TerminalLaunch,
        in requested: Space,
        pane requestedPane: PaneID?,
        orchestrator: Bool = false,
        place: (TerminalID) throws(TerminalError) -> Void,
    ) async throws(TerminalError) -> TerminalID {
        let space = orchestrator ? requested : workspace.host(requested)
        let pane = space == requested ? requestedPane : nil
        guard workspace.contains(space) else { throw .spaceRemoved }
        if let pane, workspace.space(of: pane) != space { throw .paneRemoved }
        let (id, session) = workspace.newTerminal()
        do throws(TerminalError) {
            try place(id)
        } catch {
            workspace.detach(id)
            throw error
        }
        if space != requested { try? workspace.selectTerminal(id) }
        saveLayout(now: true)
        let layout = workspace.layout(of: space)
        let frame = layout.pane(of: id).flatMap { stack.frame(for: $0.id, in: layout) }
        do {
            let relay = sessions.relay(reachingOrchestrator(launch, in: space), session: session)
            let view = try await terminals.open(relay, id: id, frame: frame) { () throws(TerminalError) in
                guard workspace.space(of: id) != nil else { throw .paneRemoved }
            }
            stack.add(view)
            tabs.add(TerminalContent(id: id, view: view, terminals: terminals), as: id)
            watchSession(id)
        } catch {
            workspace.detach(id)
            saveLayout(now: true)
            sync()
            throw error
        }
        hideControlPanel()
        sync()
        show()
        return id
    }

    func resolve(_ id: TerminalID?) throws(TerminalError) -> TerminalID {
        guard let id else {
            guard let focused = workspace.focusedTerminal else { throw .noTerminal }
            return focused
        }
        guard workspace.space(of: id) != nil else { throw .unknown(id) }
        return id
    }
}

extension MainWindow: TerminalHosting {
    public func open(_ launch: TerminalLaunch) async throws(TerminalError) -> TerminalID {
        let space = workspace.selected
        return try await start(launch, in: space, pane: nil) { id in workspace.attach(id, to: space) }
    }

    public func close(_ id: TerminalID?, force: Bool) throws(TerminalError) {
        let id = try resolve(id)
        try requireSafeToEnd([id], force: force)
        end(id)
        sync()
    }

    public func text(of id: TerminalID?) throws(TerminalError) -> String {
        try tabs.text(of: resolve(id))
    }
}
