import KelpieCore
import SwiftUI

struct Sidebar: View {
    let model: WorkspaceModel

    var body: some View {
        List(selection: selection) {
            Label("Scratchpad", systemImage: "note.text")
                .tag(Space.scratchpad)
            Section {
                ForEach(model.projects) { project in
                    ProjectRow(project: project, isMissing: model.missing.contains(project.id))
                        .tag(Space.project(project.id))
                        .contextMenu {
                            Button(CommandDescriptor.removeProject.title) {
                                model.run(.removeProject, ["project": String(project.id.rawValue)])
                            }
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
