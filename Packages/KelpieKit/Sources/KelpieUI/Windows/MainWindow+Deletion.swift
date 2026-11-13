import KelpieCore

extension MainWindow {
    func confirmDeletion(of path: String) {
        show()
        Task {
            do {
                let (text, arguments) = try await plannedDeletion(of: path)
                guard await WorktreeDeletionAlert.confirm(text, in: window) else { return }
                run(.deleteWorktree, arguments)
            } catch {
                present(error, from: .deleteWorktree)
            }
        }
    }

    func confirmDeletion(of paths: [String]) {
        if paths.count == 1 { return confirmDeletion(of: paths[0]) }
        guard !paths.isEmpty else { return }
        show()
        Task {
            do {
                var planned: [(text: WorktreeDeletionText, arguments: [String: String])] = []
                for path in paths {
                    try await planned.append(plannedDeletion(of: path))
                }
                guard await WorktreeDeletionAlert.confirm(WorktreeDeletionText(many: planned.map(\.text)), in: window) else { return }
                model.sidebarSelection.clear()
                let failures = await deleteAll(planned)
                if !failures.isEmpty { WorktreeDeletionAlert.report(failures, in: window) }
            } catch {
                present(error, from: .deleteWorktree)
            }
        }
    }

    /// Programs in the worktree's terminals stop with a confirmed deletion, so the request forces them.
    private func plannedDeletion(of path: String) async throws -> (WorktreeDeletionText, [String: String]) {
        let project = try workspace.deletionTarget(of: path)
        let deletion = try await worktreeTasks.deletion(of: path, in: project)
        let ending = workspace.terminals(in: .worktree(path))
        let running = risks(of: ending).map(\.risk)
        let text = WorktreeDeletionText(deletion, terminals: ending.count, running: running)
        return (text, deletion.arguments.merging(running.isEmpty ? [:] : ["force": "true"]) { $1 })
    }

    /// All rows dim at once, and each failure names its worktree, because one alert reports them together.
    private func deleteAll(_ planned: [(text: WorktreeDeletionText, arguments: [String: String])]) async -> [String] {
        let deletions = planned.map { text, arguments in
            Task { () -> String? in
                do {
                    _ = try await registry.run(CommandDescriptor.deleteWorktree.id, arguments: arguments)
                    return nil
                } catch {
                    let reason = FailureText.of(error, from: .deleteWorktree)?.details ?? String(describing: error)
                    return "\(text.name): \(reason)"
                }
            }
        }
        var failures: [String] = []
        for deletion in deletions {
            if let failure = await deletion.value { failures.append(failure) }
        }
        return failures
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
            try await worktreeTasks.whenFree(project.id) {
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
