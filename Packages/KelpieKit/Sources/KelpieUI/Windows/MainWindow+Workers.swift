import Foundation
import KelpieCore

extension MainWindow {
    /// The worktree comes from the same path as `worktree.create`, but the user's selection stays where it is.
    func startWorker(_ request: WorkerStartRequest, cap: Int) async throws -> WorkerSnapshot {
        guard let orchestration else { throw WorkerError.noOrchestrator }
        let project = try workspace.project(matching: request.project)
        try orchestration.reserve(cap: cap)
        defer { orchestration.release() }
        let worktree = try await addWorktree(WorktreeRequest(project: project.id, source: request.source))
        let space = Space.worktree(worktree.path)
        let launch = orchestration.folder.workerLaunch(request.agent, in: worktree.path)
        let id = try await start(launch, in: space, pane: nil) { id in workspace.attach(id, to: space) }
        guard let session = workspace.session(of: id) else { throw TerminalError.unknown(id) }
        let worker = OwnedWorker(
            session: session, project: project.folder, worktree: worktree.path, branch: worktree.branch, started: Date(), workflow: request.workflow,
        )
        orchestration.add(worker)
        orchestration.note(session, .started(workflow: request.workflow, at: Date()))
        Log.orchestrator.info("started a worker in terminal \(id.rawValue, privacy: .public)")
        sync()
        guard let snapshot = snapshot(of: worker) else { throw TerminalError.unknown(id) }
        return snapshot
    }

    /// Workers whose terminal is gone are dropped, and the rest are listed in the order they started.
    func workerSnapshots() -> [WorkerSnapshot] {
        orchestration?.roster.workers.compactMap(snapshot(of:)) ?? []
    }

    func agentListings() -> [AgentListing] {
        let workers = Set(orchestration?.roster.workers.map(\.session) ?? [])
        return allSpaces.flatMap { space in
            let name = workspace.project(of: space).flatMap { workspace.project($0)?.name } ?? (space == .orchestrator ? "Orchestrator" : "Scratchpad")
            return workspace.layout(of: space).terminals.compactMap { id -> AgentListing? in
                guard let status = agents.live[id] else { return nil }
                let worker = workspace.session(of: id).map(workers.contains) ?? false
                return AgentListing(terminal: id, project: name, branch: model.branch(of: space), status: status, worker: worker)
            }
        }
    }

    func addWorktree(_ request: WorktreeRequest) async throws -> CreatedWorktree {
        let project = try workspace.targetProject(request.project)
        let name = try await worktreeName(of: request.source)
        let path = "\(workspacesRoot)/\(project.name)/\(name.folder)"
        let branch = request.branch ?? name.branch
        let start: WorktreeStart = if case let .existing(existing) = request.source {
            .existing(existing)
        } else {
            .newBranch(branch, base: request.base)
        }
        let added = try await worktreeTasks.add(at: path, start: start, checkout: request.checkout, in: project)
        await refreshWorktrees(of: [project.id])
        model.collapsed.remove(project.id)
        return CreatedWorktree(path: Folder.realPath(path) ?? path, branch: branch, note: added.note)
    }

    func forgetGoneWorkers() {
        guard let orchestration else { return }
        orchestration.keep(sessions: Set(orchestration.roster.workers.map(\.session).filter { workspace.terminal(holding: $0) != nil }))
    }

    func snapshot(of worker: OwnedWorker) -> WorkerSnapshot? {
        guard let terminal = workspace.terminal(holding: worker.session) else { return nil }
        let project = workspace.projects.first { $0.folder == worker.project }?.name ?? (worker.project as NSString).lastPathComponent
        let branch = branch(of: worker)
        let status = agents.live[terminal]
        return WorkerSnapshot(
            terminal: terminal, project: project, worktree: worker.worktree, branch: branch, agent: status?.state,
            since: status?.since.formatted(.iso8601), workflow: worker.workflow, step: worker.step,
            lastMessageLine: worker.lastMessage?.split(whereSeparator: \.isNewline).lazy
                .map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty },
            approval: worker.approval?.summary, pullRequest: model.pullRequest(of: .worktree(worker.worktree)).map(WorkerPullRequest.init),
            pullRequests: pullRequests(of: worker).map(WorkerPullRequest.init), stalled: stall(of: worker, in: terminal) != nil,
        )
    }

    func branch(of worker: OwnedWorker) -> String {
        workspace.worktree(of: .worktree(worker.worktree))?.branch ?? worker.branch
    }

    func pullRequests(of worker: OwnedWorker) -> [PullRequest] {
        guard let project = workspace.projects.first(where: { $0.folder == worker.project }) else { return [] }
        return IssuePullRequests.of(branch: branch(of: worker), in: pullRequestTasks.pullRequests(of: project.id))
    }

    func stall(of worker: OwnedWorker, in terminal: TerminalID, now: Date = Date()) -> Date? {
        let orchestrator = orchestratorTerminals().lazy.compactMap { self.agents.live[$0] }.first
        return WorkerStall.since(
            worker: agents.live[terminal],
            activity: worker.activity ?? [],
            approval: worker.approval,
            orchestrator: orchestrator,
            now: now,
        )
    }

    /// The dashboard reads the same snapshots as `worker.list`, with the time each agent entered its state.
    func syncWorkerRows() {
        let rows = (orchestration?.roster.workers ?? []).compactMap { worker in
            snapshot(of: worker).map { snapshot in
                let status = agents.live[snapshot.terminal]
                return WorkerRow(
                    worker: snapshot, since: status?.since, approval: worker.approval, waitingOn: status?.waitingOn,
                    stalled: stall(of: worker, in: snapshot.terminal), pullRequests: pullRequests(of: worker),
                )
            }
        }
        let before = model.workerRows.map(\.worker)
        // Noting a change saves, and the save syncs again, so the new rows must be in place first.
        if model.workerRows != rows { model.workerRows = rows }
        noteWorkerChanges(from: before, to: rows.map(\.worker))
        raiseStalls(in: rows)
        watchStalls()
        forgetGonePreview()
        syncOrchestratorActivity()
        let clones = orchestration?.cloneRequests ?? []
        if model.cloneRequests != clones { model.cloneRequests = clones }
        let running = hasOrchestratorAgent()
        if model.isOrchestratorRunning != running { model.isOrchestratorRunning = running }
        let terminal = orchestratorTerminals().first { agents.live[$0] != nil }
        let status = terminal.flatMap { agents.live[$0] }
        model.set(\.orchestratorAgent, to: status?.state)
        model.orchestratorConversation.follow(status, terminal: terminal)
        syncWaiting()
    }

    /// A pull request that opens is recorded, and one that turns merged also wakes the orchestrator.
    /// Each is told once: a relaunch looks every pull request up again, as does a search that missed one for a while.
    private func noteWorkerChanges(from before: [WorkerSnapshot], to after: [WorkerSnapshot]) {
        guard let orchestration else { return }
        for worker in after {
            guard let session = workspace.session(of: worker.terminal), let earlier = before.first(where: { $0.terminal == worker.terminal })
            else { continue }
            let known = Set(earlier.everyPullRequest.map(\.number))
            for pullRequest in worker.everyPullRequest where !known.contains(pullRequest.number) {
                let entry = ActivityEntry.pullRequestOpened(pullRequest.number, at: Date())
                if !orchestration.hasNoted(entry, for: session) { orchestration.note(session, entry) }
            }
        }
        for event in WorkerEvent.merges(from: before, to: after) {
            guard let terminal = event.terminal, let session = workspace.session(of: terminal),
                  let entry = ActivityEntry.event(event, lastMessage: nil, at: Date()), !orchestration.hasNoted(entry, for: session) else { continue }
            orchestration.raise(event, for: session)
        }
    }

    /// Each stalled turn wakes the orchestrator once, through its wait, so nothing is typed into its terminal.
    private func raiseStalls(in rows: [WorkerRow]) {
        guard let orchestration else { return }
        for row in rows where row.stalled != nil {
            guard let session = workspace.session(of: row.id), let ended = agents.live[row.id]?.since,
                  orchestration.raisedStalls[session] != ended else { continue }
            orchestration.raisedStalls[session] = ended
            orchestration.raise(WorkerEvent(.stalled, terminal: row.id), for: session)
            Log.orchestrator.info("the worker in terminal \(row.id.rawValue, privacy: .public) stalled")
        }
    }

    /// Time alone makes a worker stalled, so the rows are checked again while any worker is done.
    private func watchStalls() {
        guard let orchestration else { return }
        guard model.workerRows.contains(where: { $0.worker.agent == .done }) else {
            orchestration.stallTask?.cancel()
            orchestration.stallTask = nil
            return
        }
        guard orchestration.stallTask == nil else { return }
        orchestration.stallTask = Task { [weak self] in
            while await (try? Task.sleep(for: .seconds(15))) != nil {
                guard let self else { return }
                syncWorkerRows()
            }
        }
    }

    func recordStep(_ step: WorkerStep) throws {
        let (_, session) = try ownedWorker(step.terminal)
        orchestration?.step(session, to: step.name)
        orchestration?.note(session, .step(step.name, at: Date()))
        Log.orchestrator.info("recorded a step of the worker in terminal \(step.terminal.rawValue, privacy: .public)")
    }
}

extension MainWindow: WorkerPlacementConfiguring {
    public func apply(_ placement: WorkerPlacement) {
        model.workerPlacement = placement
        stack.place(placement)
    }

    public func apply(_ cap: WorkerCap) {
        model.workerCap = cap.limit
    }
}
