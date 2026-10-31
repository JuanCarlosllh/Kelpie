import KelpieCore

extension MainWindow {
    /// Git is asked again inside the busy guard, so work that appeared after the confirmation is never deleted unseen.
    func deleteWorktree(_ request: WorktreeDeletionRequest) async throws {
        let project = try workspace.deletionTarget(of: request.path)
        do {
            try await worktreeTasks.whileBusy(project.id) {
                let deletion = try await worktreeTasks.deletion(of: request.path, in: project)
                let branches = try deletion.branches(named: request.branches)
                guard request.force || !deletion.losesWork(deleting: branches) else { throw WorktreeError.losesWork }
                for terminal in workspace.terminals(in: .worktree(request.path)) {
                    end(terminal)
                }
                sync()
                guard deletion.isListed else { return }
                try await worktreeTasks.delete(at: request.path, in: project, branches: branches.map(\.name))
            }
        } catch {
            await refreshWorktrees()
            throw error
        }
        await refreshWorktrees()
    }
}
