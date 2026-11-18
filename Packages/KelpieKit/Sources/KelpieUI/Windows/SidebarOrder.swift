import Foundation
import KelpieCore
import SwiftUI

extension WorkspaceModel {
    var shownProjects: [ShownProject] {
        projectOrder.arrange(projects, spaces: spaces(of:), activity: agents.mapValues(AgentLine.activity(of:)), pinned: pinnedSpaces)
    }

    var shownGroups: [ShownGroup] {
        projectOrder.arrange(spaceFacts, by: groupBy, pinned: pinnedSpaces)
    }

    /// The spaces in the user order: projects as listed, each base first, then its branch worktrees and its detached ones, each as git lists them.
    var spaceFacts: [SpaceFacts] {
        projects.flatMap { project in
            spaces(of: project.id).map { space in
                let worktree = space.worktreePath.flatMap { path in repositories[project.id]?.worktrees.first { $0.path == path } }
                return SpaceFacts(
                    space: space,
                    project: project.id,
                    title: worktree?.name ?? project.name,
                    activity: agents[space].map(AgentLine.activity(of:)),
                    pullRequest: (worktree.map(\.pullRequest) ?? repositories[project.id]?.basePullRequest)?.status,
                )
            }
        }
    }

    var sidebarGroups: [SidebarGroupSnapshot] {
        guard activeSidebarSearch != nil else { return listedGroups }
        let shown = Set(SidebarRow.rows(for: self, collapsed: collapsed).compactMap(\.space?.argument))
        return listedGroups.compactMap { group in
            let spaces = group.spaces.filter(shown.contains)
            return spaces.isEmpty ? nil : SidebarGroupSnapshot(id: group.id, spaces: spaces)
        }
    }

    private var listedGroups: [SidebarGroupSnapshot] {
        guard groupBy == .project else {
            return shownGroups.map { SidebarGroupSnapshot(id: $0.group.id, spaces: $0.spaces.map(\.argument)) }
        }
        return shownProjects.map { shown in
            let spaces = detachedLast(shown.spaces ?? spaces(of: shown.project.id), of: shown.project.id)
            return SidebarGroupSnapshot(id: "project-\(shown.project.id.rawValue)", spaces: spaces.map(\.argument))
        }
    }

    /// The tree folds detached worktrees behind one row at the end of their project, even when Agent Activity ranks them higher.
    private func detachedLast(_ spaces: [Space], of project: ProjectID) -> [Space] {
        let detached = Set(repositories[project]?.worktrees.filter(\.isDetached).map(\.path) ?? [])
        let isDetached = { (space: Space) in space.worktreePath.map(detached.contains) ?? false }
        return spaces.filter { !isDetached($0) } + spaces.filter(isDetached)
    }

    func projectName(of space: Space) -> String? {
        SidebarRow.owner(of: space, in: self).flatMap { id in projects.first { $0.id == id }?.name }
    }

    /// A drag or a move changes the manual order, which only the project tree with Manual sort shows.
    var canReorder: Bool {
        groupBy == .project && projectOrder == .manual
    }

    /// The highlight needs its row, and a Deleting… row has no agents left.
    private var pinnedSpaces: Set<Space> {
        Set([selected] + repositories.values.flatMap(\.worktrees).filter(\.isDeleting).map { Space.worktree($0.path) })
    }
}

extension AgentLine {
    static func activity(of lines: [AgentLine]) -> SpaceActivity {
        SpaceActivity(state: lines.map(\.state).max() ?? .idle, latest: lines.map(\.since).max() ?? .distantPast)
    }
}

/// The header button and the View menu both run `sidebar.group`, so the socket sees the same change.
struct SidebarGroupingPicker: View {
    let model: WorkspaceModel

    var body: some View {
        Picker(CommandDescriptor.groupSidebar.title, selection: Binding(get: { model.groupBy }, set: { model.run(.groupSidebar, ["mode": $0.rawValue]) })) {
            ForEach(SidebarGrouping.allCases, id: \.self) { Text($0.title) }
        }
    }
}

/// The header button and the View menu both run `sidebar.sort`, so the socket sees the same change.
struct ProjectOrderPicker: View {
    let model: WorkspaceModel

    var body: some View {
        Picker(CommandDescriptor.sortSidebar.title, selection: Binding(get: { model.projectOrder }, set: { model.run(.sortSidebar, ["mode": $0.rawValue]) })) {
            ForEach(ProjectOrder.allCases, id: \.self) { Text($0.title) }
        }
    }
}

struct ProjectsHeader: View {
    let model: WorkspaceModel

    var body: some View {
        HStack {
            Text("Projects")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Menu("Group and Sort", systemImage: "arrow.up.arrow.down") {
                Section(CommandDescriptor.groupSidebar.title) {
                    SidebarGroupingPicker(model: model)
                        .pickerStyle(.inline)
                        .labelsHidden()
                }
                Section(CommandDescriptor.sortSidebar.title) {
                    ProjectOrderPicker(model: model)
                        .pickerStyle(.inline)
                        .labelsHidden()
                }
            }
            .labelStyle(.iconOnly)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .hoverHighlight()
            .help("Group and Sort")
            .accessibilityValue("\(model.groupBy.title), \(model.projectOrder.title)")
            Button(CommandDescriptor.addProject.title, systemImage: "plus", action: model.addProject)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .hoverHighlight()
                .help(CommandDescriptor.addProject.title)
        }
        .padding(.horizontal, 8)
        .frame(height: 19)
        .padding(.top, 10)
    }
}
