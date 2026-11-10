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
        let worker = OwnedWorker(session: session, project: project.folder, worktree: worktree.path, branch: worktree.branch, started: Date())
        orchestration.add(worker)
        Log.orchestrator.info("started a worker in terminal \(id.rawValue, privacy: .public)")
        sync()
        guard let snapshot = snapshot(of: worker) else { throw TerminalError.unknown(id) }
        return snapshot
    }

    /// Workers whose terminal is gone are dropped, and the rest are listed in the order they started.
    func workerSnapshots() -> [WorkerSnapshot] {
        orchestration?.roster.workers.compactMap(snapshot(of:)) ?? []
    }

    func addWorktree(_ request: WorktreeRequest) async throws -> (path: String, branch: String) {
        let project = try workspace.targetProject(request.project)
        let name = try await worktreeName(of: request.source)
        let path = "\(workspacesRoot)/\(project.name)/\(name.folder)"
        try await worktreeTasks.add(at: path, branch: name.branch, in: project)
        await refreshWorktrees(of: [project.id])
        model.collapsed.remove(project.id)
        return (Folder.realPath(path) ?? path, name.branch)
    }

    func forgetGoneWorkers() {
        guard let orchestration else { return }
        orchestration.keep(sessions: Set(orchestration.roster.workers.map(\.session).filter { workspace.terminal(holding: $0) != nil }))
    }

    private func snapshot(of worker: OwnedWorker) -> WorkerSnapshot? {
        guard let terminal = workspace.terminal(holding: worker.session) else { return nil }
        let project = workspace.projects.first { $0.folder == worker.project }?.name ?? (worker.project as NSString).lastPathComponent
        let branch = workspace.worktree(of: .worktree(worker.worktree))?.branch ?? worker.branch
        return WorkerSnapshot(terminal: terminal, project: project, worktree: worker.worktree, branch: branch, agent: agents.live[terminal]?.state)
    }
}
