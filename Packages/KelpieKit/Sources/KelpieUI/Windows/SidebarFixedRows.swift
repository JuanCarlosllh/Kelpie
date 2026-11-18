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
            space(.orchestrator) {
                OrchestratorSidebarRow(header: OrchestratorHeader(agent: model.orchestratorAgent, rows: model.workerRows, cap: model.workerCap))
            }
            .id(SidebarRow.orchestratorID)
        }
        if model.showsFixedRow(SidebarRow.scratchpadID) {
            space(.scratchpad) {
                Label {
                    SearchHighlightedText("Scratchpad")
                } icon: {
                    Image(systemName: "note.text")
                }
            }
        }
    }

    private func space(_ space: Space, @ViewBuilder label: () -> some View) -> some View {
        SidebarItem(isSelected: shown == space.fixedRowID, isEmphasized: isEmphasized) {
            SpaceAgents(model: model, space: space, indent: 0, label: label)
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
