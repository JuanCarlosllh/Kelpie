import KelpieCore

extension MainWindow {
    func confirmDeletion(of path: String) {
        show()
        Task {
            do {
                let project = try workspace.deletionTarget(of: path)
                let deletion = try await worktreeTasks.deletion(of: path, in: project)
                let ending = workspace.terminals(in: .worktree(path))
                let running = risks(of: ending).map(\.risk)
                let text = WorktreeDeletionText(deletion, terminals: ending.count, running: running)
                guard await WorktreeDeletionAlert.confirm(text, in: window) else { return }
                run(.deleteWorktree, deletion.arguments.merging(running.isEmpty ? [:] : ["force": "true"]) { $1 })
            } catch {
                present(error, from: .deleteWorktree)
            }
        }
    }

    /// Git is asked again inside the busy guard, so work that appeared after the confirmation is never deleted unseen.
    func deleteWorktree(_ request: WorktreeDeletionRequest) async throws {
        var next = workspace
        let project = try next.beginDeletion(of: request.path)
        save(next)
        sync()
        defer {
            workspace.endDeletion(of: request.path)
            sync()
        }
        do {
            try await worktreeTasks.whileBusy(project.id) {
                let deletion = try await worktreeTasks.deletion(of: request.path, in: project)
                let branches = try deletion.branches(named: request.branches)
                guard request.force || !deletion.losesWork(deleting: branches) else { throw WorktreeError.losesWork }
                let ending = workspace.terminals(in: .worktree(request.path))
                try requireSafeToEnd(ending, force: request.force)
                for terminal in ending {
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
