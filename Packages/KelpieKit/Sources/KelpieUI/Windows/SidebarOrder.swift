import Foundation
import KelpieCore
import SwiftUI

extension WorkspaceModel {
    var shownProjects: [ShownProject] {
        projectOrder.arrange(projects, spaces: spaces(of:), activity: agents.mapValues(AgentLine.activity(of:)), pinned: pinnedSpaces)
    }

    /// The highlight needs its row, and a Deleting… row has no agents left.
    private var pinnedSpaces: Set<Space> {
        Set([selected] + repositories.values.flatMap(\.worktrees).filter(\.isDeleting).map { Space.worktree($0.path) })
    }
}

extension AgentLine {
    static func activity(of lines: [AgentLine]) -> SpaceActivity {
        SpaceActivity(isWaiting: lines.contains { $0.state == .waiting }, latest: lines.map(\.since).max() ?? .distantPast)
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
            Menu(CommandDescriptor.sortSidebar.title, systemImage: "arrow.up.arrow.down") {
                ProjectOrderPicker(model: model)
                    .pickerStyle(.inline)
                    .labelsHidden()
            }
            .labelStyle(.iconOnly)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .hoverHighlight()
            .help(CommandDescriptor.sortSidebar.title)
            .accessibilityValue(model.projectOrder.title)
            Button(CommandDescriptor.addProject.title, systemImage: "plus", action: model.addProject)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .hoverHighlight()
        }
        .padding(.horizontal, 8)
        .frame(height: 19)
        .padding(.top, 10)
    }
}
