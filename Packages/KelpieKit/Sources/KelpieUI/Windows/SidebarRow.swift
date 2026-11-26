import KelpieCore

/// What Left and Right open or close: a project, the Detached row at its end, or a space's companions.
enum SidebarFold: Equatable {
    case project(ProjectID)
    case detached(ProjectID)
    case companions(Space)
}

struct ProjectRail: Equatable {
    let color: ProjectColor?
}

/// One flat list with stable IDs, so row transitions, scrolling and keyboard stops all find the same row.
enum SidebarRow: Identifiable, Equatable {
    case project(Project, isMissing: Bool)
    case header(Project, isExpanded: Bool, isBusy: Bool)
    case base(Project, label: String, pullRequest: PullRequest?, jiraIssue: JiraRowIssue? = nil)
    case worktree(WorktreeRow)
    case detached(Project, paths: [String], isExpanded: Bool)
    case group(SpaceGroup, count: Int)

    var id: String {
        switch self {
        case let .project(project, _), let .header(project, _, _): "project-\(project.id.rawValue)"
        case let .base(project, _, _, _): "base-\(project.id.rawValue)"
        case let .worktree(row): "worktree-\(row.path)"
        case let .detached(project, _, _): "detached-\(project.id.rawValue)"
        case let .group(group, _): "group-\(group.id)"
        }
    }

    /// A search opens every project and Detached row, so a match never hides behind a fold.
    @MainActor
    static func rows(for model: WorkspaceModel, collapsed: Set<ProjectID>, openDetached: Set<ProjectID> = []) -> [SidebarRow] {
        let interval = Log.signposts.beginInterval("sidebar rows")
        defer { Log.signposts.endInterval("sidebar rows", interval) }
        guard let search = model.activeSidebarSearch else { return listed(for: model, collapsed: collapsed, openDetached: openDetached) }
        return searched(listed(for: model, collapsed: [], openDetached: Set(model.projects.map(\.id))), by: search, in: model)
    }

    @MainActor
    private static func listed(for model: WorkspaceModel, collapsed: Set<ProjectID>, openDetached: Set<ProjectID>) -> [SidebarRow] {
        guard model.groupBy == .project else { return groupedRows(for: model) }
        return model.shownProjects.flatMap { shown -> [SidebarRow] in
            let project = shown.project
            guard let repository = model.repositories[project.id] else {
                return [.project(project, isMissing: model.missing.contains(project.id))]
            }
            let isExpanded = !collapsed.contains(project.id)
            let header = SidebarRow.header(project, isExpanded: isExpanded, isBusy: model.busy.contains(project.id))
            guard isExpanded else { return [header] }
            let children = [SidebarRow.base(project, label: repository.baseLabel, pullRequest: repository.basePullRequest, jiraIssue: repository.baseJiraIssue)]
                + repository.worktrees.map(SidebarRow.worktree)
            let shownChildren = shown.spaces.map { spaces in spaces.compactMap { space in children.first { $0.space == space } } } ?? children
            return [header] + shownChildren.filter { !$0.isDetachedWorktree }
                + folded(shownChildren.filter(\.isDetachedWorktree), of: project, isOpen: openDetached.contains(project.id))
        }
    }

    /// A worktree being deleted takes no selection and runs no agents, so the row never stands for it.
    private static func folded(_ rows: [SidebarRow], of project: Project, isOpen: Bool) -> [SidebarRow] {
        guard !rows.isEmpty else { return [] }
        let paths = rows.filter { !$0.isDeleting }.compactMap(\.space?.worktreePath)
        return [.detached(project, paths: paths, isExpanded: isOpen)] + (isOpen ? rows : [])
    }

    /// Outside Project grouping the rows are spaces, and collapsing a project hides nothing.
    @MainActor
    private static func groupedRows(for model: WorkspaceModel) -> [SidebarRow] {
        model.shownGroups.flatMap { shown -> [SidebarRow] in
            let header = shown.group == .all ? [] : [SidebarRow.group(shown.group, count: shown.spaces.count)]
            return header + shown.spaces.compactMap { row(for: $0, in: model) }
        }
    }

    @MainActor
    private static func row(for space: Space, in model: WorkspaceModel) -> SidebarRow? {
        switch space {
        case .orchestrator, .scratchpad:
            return nil
        case let .project(id):
            guard let project = model.projects.first(where: { $0.id == id }) else { return nil }
            guard let repository = model.repositories[id] else { return .project(project, isMissing: model.missing.contains(id)) }
            return .base(project, label: repository.baseLabel, pullRequest: repository.basePullRequest, jiraIssue: repository.baseJiraIssue)
        case let .worktree(path):
            return model.repositories.values.lazy.flatMap(\.worktrees).first { $0.path == path }.map(SidebarRow.worktree)
        }
    }
}

/// Where Up and Down land: the Control Panel above the Orchestrator, or a space.
enum SidebarStop: Equatable {
    case controlPanel
    case space(Space)

    @MainActor
    static func moving(_ offset: Int, from stop: SidebarStop, in rows: [SidebarRow], model: WorkspaceModel) -> SidebarStop? {
        switch stop {
        case .controlPanel:
            return offset > 0 ? SidebarRow.stops(in: rows, fixed: model.fixedStops).first.map { .space($0.space) } : nil
        case let .space(selected):
            if let space = SidebarRow.moving(offset, from: selected, in: rows, model: model) { return .space(space) }
            let first = SidebarRow.stops(in: rows, fixed: model.fixedStops).first?.id
            let isFirst = first != nil && SidebarRow.highlighted(selected, in: rows, model: model) == first
            return offset < 0 && isFirst && model.showsFixedRow(SidebarRow.controlPanelID) ? .controlPanel : nil
        }
    }
}

extension SidebarRow {
    static let scratchpadID = "scratchpad"
    static let orchestratorID = "orchestrator"
    static let controlPanelID = "control-panel"
    static let fixedStops: [(id: String, space: Space)] = [(orchestratorID, .orchestrator), (scratchpadID, .scratchpad)]

    var space: Space? {
        switch self {
        case let .project(project, _), let .base(project, _, _, _): .project(project.id)
        case let .worktree(row): .worktree(row.path)
        case .header, .detached, .group: nil
        }
    }

    var pullRequest: PullRequest? {
        switch self {
        case let .base(_, _, pullRequest, _): pullRequest
        case let .worktree(row): row.pullRequest
        case .project, .header, .detached, .group: nil
        }
    }

    var jiraIssue: JiraRowIssue? {
        switch self {
        case let .base(_, _, _, jiraIssue): jiraIssue
        case let .worktree(row): row.jiraIssue
        case .project, .header, .detached, .group: nil
        }
    }

    var accessibilityValue: String {
        if case let .header(_, isExpanded, _) = self { return isExpanded ? "Expanded" : "Collapsed" }
        if case let .detached(_, _, isExpanded) = self { return isExpanded ? "Expanded" : "Collapsed" }
        if isDeleting { return "Deleting" }
        let issue = jiraIssue.map { "Jira issue \($0.issue.key.rawValue)" }
        let pullRequest = pullRequest.map { "Pull request \($0.number), \($0.status.label.lowercased())" }
        return [issue, pullRequest].compactMap(\.self).joined(separator: ", ")
    }

    /// A collapsed header or Detached row stands for its hidden rows, so a keyboard user can reach and open it.
    static func stops(in rows: [SidebarRow], fixed: [(id: String, space: Space)] = fixedStops) -> [(id: String, space: Space)] {
        fixed + rows.filter { !$0.isDeleting }.compactMap { row in
            if case let .header(project, false, _) = row { return (row.id, .project(project.id)) }
            if case let .detached(_, paths, false) = row, let first = paths.first { return (row.id, .worktree(first)) }
            return row.space.map { (row.id, $0) }
        }
    }

    @MainActor
    static func highlighted(_ selected: Space, in rows: [SidebarRow], model: WorkspaceModel) -> String? {
        if let stop = stops(in: rows, fixed: model.fixedStops).first(where: { $0.space == selected }) { return stop.id }
        if let row = rows.first(where: { $0.hides(selected) }) { return row.id }
        return header(of: selected, in: rows, model: model).flatMap { $0.expansion?.isExpanded == false ? $0.id : nil }
    }

    @MainActor
    static func moving(_ offset: Int, from selected: Space, in rows: [SidebarRow], model: WorkspaceModel) -> Space? {
        let stops = stops(in: rows, fixed: model.fixedStops)
        guard let id = highlighted(selected, in: rows, model: model), let index = stops.firstIndex(where: { $0.id == id }) else { return nil }
        let target = stops[min(max(index + offset, 0), stops.count - 1)].space
        return target == selected ? nil : target
    }

    /// Left closes the open companions of the selected space, then the open Detached row of a shown detached worktree,
    /// and the project otherwise.
    @MainActor
    static func collapsing(_ selected: Space, in rows: [SidebarRow], model: WorkspaceModel) -> SidebarFold? {
        if model.isCompanionFoldOpen(of: selected), shows(selected, in: rows) { return .companions(selected) }
        if case let .detached(project, _, true)? = detachedRow(holding: selected, in: rows) { return .detached(project.id) }
        return header(of: selected, in: rows, model: model)?.expansion.flatMap { $0.isExpanded ? .project($0.project) : nil }
    }

    /// Right opens a closed project first, then the Detached row that still hides the selection, then its companions.
    @MainActor
    static func expanding(_ selected: Space, in rows: [SidebarRow], model: WorkspaceModel) -> SidebarFold? {
        if let expansion = header(of: selected, in: rows, model: model)?.expansion, !expansion.isExpanded { return .project(expansion.project) }
        if case let .detached(project, _, false)? = detachedRow(holding: selected, in: rows) { return .detached(project.id) }
        if model.companions[selected] != nil, !model.isCompanionFoldOpen(of: selected) { return .companions(selected) }
        return nil
    }

    private static func shows(_ space: Space, in rows: [SidebarRow]) -> Bool {
        rows.contains { $0.space == space }
    }

    /// A project tree leaves a gap before each later project, and a grouped list only before each later group.
    static func spaced(in rows: [SidebarRow], byProject: Bool = true) -> Set<String> {
        Set(rows.dropFirst().filter { byProject ? !$0.isChild : $0.isGroup }.map(\.id))
    }

    /// In the tree a project's rows hang off a rail in its colour, so they read as one group under the header.
    static func rails(in rows: [SidebarRow]) -> [String: ProjectRail] {
        var rails: [String: ProjectRail] = [:]
        var color: ProjectColor?
        for row in rows {
            if let project = row.movable { color = project.color } else if row.isChild { rails[row.id] = ProjectRail(color: color) }
        }
        return rails
    }

    /// The project that a drag, Move Up or Move Down of this row moves.
    var movable: Project? {
        switch self {
        case let .project(project, _), let .header(project, _, _): project
        case .base, .worktree, .detached, .group: nil
        }
    }

    /// Moving by one takes the neighbour's place, which is also its index counted without the moved project.
    static func index(moving project: ProjectID, by offset: Int, in projects: [ProjectID]) -> Int? {
        guard let source = projects.firstIndex(of: project) else { return nil }
        let target = source + offset
        return projects.indices.contains(target) ? target : nil
    }

    var isDeleting: Bool {
        if case let .worktree(row) = self { row.isDeleting } else { false }
    }

    var isHeader: Bool {
        if case .detached = self { return true }
        return expansion != nil || isGroup
    }

    var isGroup: Bool {
        if case .group = self { true } else { false }
    }

    var isChild: Bool {
        switch self {
        case .base, .worktree, .detached: true
        case .project, .header, .group: false
        }
    }

    var isDetachedWorktree: Bool {
        if case let .worktree(row) = self { row.isDetached } else { false }
    }

    /// What a click on the row opens or closes, where a click selects nothing.
    var fold: SidebarFold? {
        switch self {
        case let .header(project, _, _): .project(project.id)
        case let .detached(project, _, _): .detached(project.id)
        case .project, .base, .worktree, .group: nil
        }
    }

    /// The tree indents a project's rows, and the worktrees of its open Detached row once more.
    var treeDepth: Int {
        isDetachedWorktree ? 2 : isChild ? 1 : 0
    }

    private var expansion: (project: ProjectID, isExpanded: Bool)? {
        if case let .header(project, isExpanded, _) = self { (project.id, isExpanded) } else { nil }
    }

    private func hides(_ space: Space) -> Bool {
        guard case let .detached(_, paths, false) = self, let path = space.worktreePath else { return false }
        return paths.contains(path)
    }

    private static func detachedRow(holding space: Space, in rows: [SidebarRow]) -> SidebarRow? {
        guard let path = space.worktreePath else { return nil }
        return rows.first { if case let .detached(_, paths, _) = $0 { paths.contains(path) } else { false } }
    }

    @MainActor
    private static func header(of space: Space, in rows: [SidebarRow], model: WorkspaceModel) -> SidebarRow? {
        guard let owner = owner(of: space, in: model) else { return nil }
        return rows.first { $0.expansion?.project == owner }
    }

    @MainActor
    static func owner(of space: Space, in model: WorkspaceModel) -> ProjectID? {
        switch space {
        case .orchestrator, .scratchpad: nil
        case let .project(id): id
        case let .worktree(path): model.repositories.first { $0.value.worktrees.contains { $0.path == path } }?.key
        }
    }
}
