import KelpieCore
import SwiftUI

struct Sidebar: View {
    private static let childIndent = 24.0

    let model: WorkspaceModel
    @State private var collapsed: Set<ProjectID> = []

    var body: some View {
        List(selection: selection) {
            Label("Scratchpad", systemImage: "note.text")
                .tag(Space.scratchpad)
            Section {
                ForEach(SidebarRow.rows(for: model, collapsed: collapsed)) { row in
                    rowView(row)
                }
            } header: {
                HStack {
                    Text("Projects")
                    Spacer()
                    Button(CommandDescriptor.addProject.title, systemImage: "plus", action: model.addProject)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
        }
    }

    @ViewBuilder
    private func rowView(_ row: SidebarRow) -> some View {
        switch row {
        case let .project(project, isMissing):
            ProjectRow(project: project, isMissing: isMissing)
                .tag(Space.project(project.id))
                .contextMenu { RemoveProjectButton(project: project, model: model) }
        case let .header(project, isExpanded, isCreating):
            ProjectHeader(project: project, isExpanded: isExpanded, isCreating: isCreating, model: model) {
                if isExpanded {
                    collapsed.insert(project.id)
                } else {
                    collapsed.remove(project.id)
                }
            }
            .selectionDisabled()
        case let .base(project, label):
            Label(label, systemImage: "house")
                .padding(.leading, Self.childIndent)
                .tag(Space.project(project.id))
                .help(project.folder)
        case let .worktree(worktree):
            WorktreeRowView(row: worktree)
                .padding(.leading, Self.childIndent)
                .tag(Space.worktree(worktree.path))
        }
    }

    private var selection: Binding<Space?> {
        Binding {
            model.selected
        } set: { space in
            guard let space, space != model.selected else { return }
            model.run(.selectSpace, ["space": space.argument])
        }
    }
}

private struct ProjectRow: View {
    let project: Project
    let isMissing: Bool

    var body: some View {
        Label(project.name, systemImage: isMissing ? "exclamationmark.triangle" : "folder")
            .foregroundStyle(isMissing ? .secondary : .primary)
            .help(isMissing ? "The folder of this project is missing." : project.folder)
    }
}

private struct ProjectHeader: View {
    private static let chevronWidth = 12.0
    private static let spacing = 6.0

    let project: Project
    let isExpanded: Bool
    let isCreating: Bool
    let model: WorkspaceModel
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: Self.spacing) {
            Button(action: toggle) {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: Self.chevronWidth)
            }
            .buttonStyle(.borderless)
            .help(isExpanded ? "Hide Worktrees" : "Show Worktrees")
            Label(project.name, systemImage: "folder")
                .help(project.folder)
            Spacer()
            if isCreating {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button(CommandDescriptor.createWorktree.title, systemImage: "plus.circle") {
                    model.createWorktree(in: project.id)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help(CommandDescriptor.createWorktree.title)
            }
        }
        // The chevron sits in the gutter, so the folder icon lines up with the other rows.
        .padding(.leading, -(Self.chevronWidth + Self.spacing))
        .contextMenu { RemoveProjectButton(project: project, model: model) }
    }
}

private struct WorktreeRowView: View {
    let row: WorktreeRow

    var body: some View {
        Label(row.name, systemImage: row.isMissing ? "exclamationmark.triangle" : "arrow.triangle.branch")
            .foregroundStyle(row.isMissing ? .secondary : .primary)
            .help(row.isMissing ? "The folder of this worktree is missing." : "\(row.detail)\n\(row.path)")
    }
}

private struct RemoveProjectButton: View {
    let project: Project
    let model: WorkspaceModel

    var body: some View {
        Button(CommandDescriptor.removeProject.title) {
            model.run(.removeProject, ["project": String(project.id.rawValue)])
        }
    }
}
