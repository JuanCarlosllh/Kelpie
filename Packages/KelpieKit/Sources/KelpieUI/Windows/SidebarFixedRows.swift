import KelpieCore
import SwiftUI

/// Control Panel, Orchestrator and Scratchpad, each hidden while a search does not match its title.
struct SidebarFixedRows: View {
    let model: WorkspaceModel
    let shown: String?
    let isEmphasized: Bool
    let leave: (Space) -> Void
    let showControlPanel: () -> Void

    var body: some View {
        if model.showsFixedRow(SidebarRow.controlPanelID) {
            SidebarItem(isSelected: shown == SidebarRow.controlPanelID, isEmphasized: isEmphasized) {
                ControlPanelRow(waiting: model.waitingAgents)
            }
            .onTapGesture(perform: showControlPanel)
            .accessibilityAction { showControlPanel() }
        }
        if model.showsFixedRow(SidebarRow.orchestratorID) {
            space(.orchestrator, title: "Orchestrator", symbol: "point.3.connected.trianglepath.dotted")
                .id(SidebarRow.orchestratorID)
        }
        if model.showsFixedRow(SidebarRow.scratchpadID) {
            space(.scratchpad, title: "Scratchpad", symbol: "note.text")
        }
    }

    private func space(_ space: Space, title: String, symbol: String) -> some View {
        SidebarItem(isSelected: shown == space.fixedRowID, isEmphasized: isEmphasized) {
            SpaceAgents(model: model, space: space, indent: 0) {
                Label {
                    SearchHighlightedText(title)
                } icon: {
                    Image(systemName: symbol)
                }
            }
        }
        .onTapGesture { leave(space) }
        .accessibilityAction { leave(space) }
        .accessibilityActions { AgentActions(model: model, space: space) }
    }
}

private extension Space {
    var fixedRowID: String? {
        switch self {
        case .orchestrator: SidebarRow.orchestratorID
        case .scratchpad: SidebarRow.scratchpadID
        case .project, .worktree: nil
        }
    }
}
