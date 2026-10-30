import KelpieCore

/// The sidebar is one flat list. A disclosure group that replaced a plain project row left an orphan row view on screen.
enum SidebarRow: Identifiable, Equatable {
    case project(Project, isMissing: Bool)
    case header(Project, isExpanded: Bool, isCreating: Bool)
    case base(Project, label: String)
    case worktree(WorktreeRow)

    var id: String {
        switch self {
        case let .project(project, _), let .header(project, _, _): "project-\(project.id.rawValue)"
        case let .base(project, _): "base-\(project.id.rawValue)"
        case let .worktree(row): "worktree-\(row.path)"
        }
    }

    @MainActor
    static func rows(for model: WorkspaceModel, collapsed: Set<ProjectID>) -> [SidebarRow] {
        model.projects.flatMap { project -> [SidebarRow] in
            guard let repository = model.repositories[project.id] else {
                return [.project(project, isMissing: model.missing.contains(project.id))]
            }
            let isExpanded = !collapsed.contains(project.id)
            let header = SidebarRow.header(project, isExpanded: isExpanded, isCreating: model.creating.contains(project.id))
            guard isExpanded else { return [header] }
            return [header, .base(project, label: repository.baseLabel)] + repository.worktrees.map(SidebarRow.worktree)
        }
    }
}
