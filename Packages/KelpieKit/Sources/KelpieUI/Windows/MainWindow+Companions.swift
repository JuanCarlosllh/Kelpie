import Foundation
import KelpieCore

/// Folders outside every project, by the folder of the edited file, so a burst of edits asks git once.
struct OutsideCheckouts {
    private var known: [String: String?] = [:]

    func checkout(of folder: String) -> String?? {
        known[folder]
    }

    mutating func remember(_ checkout: String?, of folder: String) {
        if known.count > 256 { known = [:] }
        known[folder] = .some(checkout)
    }
}

extension MainWindow {
    /// Every edit that went through reaches here once, because the next tool start clears it.
    func noteEdit(_ current: AgentStatus?, after previous: AgentStatus?, of id: TerminalID) {
        guard let edited = current?.detail.edited, edited != previous?.detail.edited, let home = workspace.space(of: id) else { return }
        let file = Folder.realPath(edited) ?? edited
        switch workspace.companionTarget(ofEditAt: file, from: home) {
        case nil:
            return
        case let .space(space)?:
            if let folder = workspace.folder(of: space) { link(folder, to: home, by: id) }
        case .outside?:
            let parent = (file as NSString).deletingLastPathComponent
            if let known = outsideCheckouts.checkout(of: parent) {
                if let checkout = known { link(checkout, to: home, by: id) }
                return
            }
            Task {
                let checkout = await worktreeTasks.checkout(holding: file)
                outsideCheckouts.remember(checkout, of: parent)
                if let checkout { link(checkout, to: home, by: id) }
            }
        }
    }

    private func link(_ folder: String, to home: Space, by terminal: TerminalID) {
        guard workspace.contains(home), workspace.space(of: terminal) == home else { return }
        var next = workspace
        let isNew = next.link(folder, to: home, at: Date())
        guard next.saved != workspace.saved else { return }
        save(next)
        scheduleSync(.worktrees)
        guard isNew else { return }
        Log.projects.info("terminal \(terminal.rawValue, privacy: .public) linked a companion")
        noteCompanion(folder, of: terminal)
    }

    /// A worker's first edit in another checkout tells the orchestrator that its task spans more than one.
    private func noteCompanion(_ folder: String, of terminal: TerminalID) {
        guard let orchestration, let session = workspace.session(of: terminal), orchestration.roster.worker(session) != nil else { return }
        let space = workspace.space(atFolder: folder)
        let project = space.flatMap(workspace.project(of:)).flatMap(workspace.project)
        var details = ["folder": folder, "project": project?.name ?? (folder as NSString).lastPathComponent]
        if let branch = space.flatMap(workspace.worktree(of:))?.branch { details["branch"] = branch }
        orchestration.raise(WorkerEvent(.companion, terminal: terminal, details: details), for: session)
    }

    func unlinkCompanion(_ request: CompanionUnlinkRequest) throws {
        var next = workspace
        try next.unlink(request.folder, from: request.home)
        try store.commit(next, to: &workspace)
        sync()
    }

    /// The companions of each home, newest edit first. A home that git no longer lists shows none.
    func companionLines() -> [Space: [CompanionLine]] {
        workspace.companionLinks.sorted { $0.edited > $1.edited }.reduce(into: [:]) { lines, link in
            guard let home = workspace.space(atFolder: link.home) else { return }
            lines[home, default: []].append(companionLine(link, of: home))
        }
    }

    /// The homes whose agents edit in each companion space, for its link mark and its menu.
    func companionHomes() -> [Space: [CompanionHome]] {
        workspace.companionLinks.reduce(into: [:]) { homes, link in
            guard let space = workspace.space(atFolder: link.folder), let home = workspace.space(atFolder: link.home) else { return }
            homes[space, default: []].append(CompanionHome(space: home, title: companionTitle(of: home)))
        }
    }

    private func companionLine(_ link: CompanionLink, of home: Space) -> CompanionLine {
        let space = workspace.space(atFolder: link.folder)
        let project = space.flatMap(workspace.project(of:)).flatMap(workspace.project)
        let checkout = space.flatMap(workspace.worktree(of:))
        let pullRequest = project.flatMap { project in checkout?.branch.flatMap { pullRequestTasks.pullRequests(of: project.id)[$0] } }
        return CompanionLine(
            home: home, homeFolder: link.home, folder: link.folder, space: space, project: project?.name ?? (link.folder as NSString).lastPathComponent,
            color: project?.color, checkout: checkout?.checkout, pullRequest: pullRequest, edited: link.edited,
        )
    }

    private func companionTitle(of space: Space) -> String {
        let project = workspace.project(of: space).flatMap(workspace.project)?.name ?? ""
        let checkout = workspace.worktree(of: space)?.checkout ?? (space.worktreePath as NSString?)?.lastPathComponent ?? ""
        return [project, checkout].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
