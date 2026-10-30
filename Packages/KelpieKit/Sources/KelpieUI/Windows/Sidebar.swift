import KelpieCore
import SwiftUI

struct Sidebar: View {
    let model: WorkspaceModel
    @State private var collapsed: Set<ProjectID> = []

    var body: some View {
        List(selection: selection) {
            Label("Scratchpad", systemImage: "note.text")
                .tag(Space.scratchpad)
            Section {
                ForEach(model.projects) { project in
                    if let rows = model.repositories[project.id] {
                        DisclosureGroup(isExpanded: expansion(of: project.id)) {
                            Label(rows.baseLabel, systemImage: "house")
                                .tag(Space.project(project.id))
                                .help(project.folder)
                            ForEach(rows.worktrees) { row in
                                WorktreeRowView(row: row)
                                    .tag(Space.worktree(row.path))
                            }
                        } label: {
                            ProjectHeader(project: project, model: model)
                        }
                    } else {
                        ProjectRow(project: project, isMissing: model.missing.contains(project.id))
                            .tag(Space.project(project.id))
                            .contextMenu { RemoveProjectButton(project: project, model: model) }
                    }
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

    private func expansion(of id: ProjectID) -> Binding<Bool> {
        Binding {
            !collapsed.contains(id)
        } set: { isExpanded in
            if isExpanded {
                collapsed.remove(id)
            } else {
                collapsed.insert(id)
            }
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
    let project: Project
    let model: WorkspaceModel

    var body: some View {
        HStack {
            Label(project.name, systemImage: "folder")
                .help(project.folder)
            Spacer()
            if model.creating.contains(project.id) {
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
