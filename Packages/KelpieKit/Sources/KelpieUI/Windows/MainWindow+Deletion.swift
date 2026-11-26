import KelpieCore

extension MainWindow {
    func confirmDeletion(of path: String) {
        confirmDeletion(of: [path])
    }

    func confirmDeletion(of paths: [String]) {
        guard !paths.isEmpty else { return }
        show()
        Task {
            do {
                let targets = try await checking(paths)
                let companions = await checkingCompanions(of: paths)
                let text = targets.count == 1 ? targets[0].text : WorktreeDeletionText(many: targets.map(\.text))
                guard let chosen = await WorktreeDeletionAlert.confirm(text, companions: companions.map(\.text), in: window) else { return }
                model.sidebarSelection.clear()
                let planned = targets + chosen.map { companions[$0] }
                guard planned.count > 1 else { return run(.deleteWorktree, planned[0].arguments) }
                let failures = await deleteAll(planned)
                if !failures.isEmpty { WorktreeDeletionAlert.report(failures, in: window) }
            } catch {
                present(error, from: .deleteWorktree)
            }
        }
    }

    /// Each check asks git several questions, so the worktrees are checked side by side while their rows say so.
    private func checking(_ paths: [String]) async throws -> [(text: WorktreeDeletionText, arguments: [String: String])] {
        model.checkingDeletion.formUnion(paths)
        defer { model.checkingDeletion.subtract(paths) }
        let checks = paths.map { path in Task { try await plannedDeletion(of: path) } }
        var planned: [(text: WorktreeDeletionText, arguments: [String: String])] = []
        for check in checks {
            try await planned.append(check.value)
        }
        return planned
    }

    /// Each box starts unchecked, so a companion goes only when the user asks. One that git cannot check is left out.
    private func checkingCompanions(of paths: [String]) async -> [(text: WorktreeDeletionText, arguments: [String: String])] {
        let candidates = workspace.removableCompanions(of: paths.map(Space.worktree), sparing: workerWorktrees()).filter { !paths.contains($0) }
        let checks = candidates.map { path in Task { try? await plannedDeletion(of: path) } }
        var planned: [(text: WorktreeDeletionText, arguments: [String: String])] = []
        for check in checks {
            if let found = await check.value { planned.append(found) }
        }
        return planned
    }

    func workerWorktrees() -> Set<String> {
        Set(orchestration?.roster.workers.map { Folder.realPath($0.worktree) ?? $0.worktree } ?? [])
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
        let listing = workspace.projects.map(\.id).filter { id in workspace.worktrees(of: id).contains { $0.path == request.path } }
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
                guard request.force || !deletion.isLocked else { throw WorktreeError.locked }
                let ending = workspace.terminals(in: .worktree(request.path))
                try requireSafeToEnd(ending, force: request.force)
                for terminal in ending {
                    end(terminal)
                }
                sync()
                guard deletion.isListed else { return }
                try await worktreeTasks.delete(at: request.path, in: project, branches: branches.map(\.name), unlocking: deletion.isLocked)
            }
        } catch {
            await refreshWorktrees(of: listing)
            throw error
        }
        var cleared = workspace
        cleared.forgetCompanions(at: [request.path])
        save(cleared)
        await refreshWorktrees(of: listing)
    }
}
