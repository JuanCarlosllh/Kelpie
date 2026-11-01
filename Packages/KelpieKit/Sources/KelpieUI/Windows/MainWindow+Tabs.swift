import KelpieCore
import SwiftUI

extension MainWindow {
    func tab(_ id: TerminalID) -> TerminalTab {
        let status = terminals.status(of: id)
        return TerminalTab(
            id: id,
            title: status?.title ?? "Terminal",
            exitCode: status?.exitCode,
            hasActivity: activity.terminals.contains(id),
            agent: agents.live[id]?.state,
        )
    }

    func noteActivity(_ id: TerminalID) {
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
        guard let view = workspace.focusedTerminal.flatMap(terminals.view(of:)) else { return }
        window.makeFirstResponder(view)
    }

    func closeOthers(_ id: TerminalID?) throws(TerminalError) {
        for other in try workspace.otherTabs(of: resolve(id)) {
            end(other)
        }
        sync()
    }
}
