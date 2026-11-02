import KelpieCore
import SwiftUI

extension MainWindow {
    func tab(_ id: TabID) -> TerminalTab {
        let look = tabs.look(of: id) ?? TabLook(title: "Terminal")
        return TerminalTab(
            id: id,
            title: look.title,
            exitCode: look.exitCode,
            hasActivity: activity.terminals.contains(id),
            agent: agents.live[id]?.state,
            isEdited: look.isEdited,
            isPreview: workspace.document(id)?.isPreview == true,
        )
    }

    func noteActivity(_ id: TabID) {
        activity.note(id, in: workspace)
    }

    func toggleSidebar() {
        withAnimation { model.sidebar = model.isSidebarVisible ? .detailOnly : .all }
    }

    func focusSidebar() {
        if !model.isSidebarVisible { toggleSidebar() }
        show()
        model.sidebarFocusRequested = true
    }

    func focusTerminal() {
        guard let view = workspace.focusedTerminal.flatMap(tabs.content(of:))?.focusTarget else { return }
        window.makeFirstResponder(view)
    }

    func closeOthers(_ id: TabID?) throws(TerminalError) {
        for other in try workspace.otherTabs(of: resolve(id)) {
            end(other)
        }
        sync()
    }
}
