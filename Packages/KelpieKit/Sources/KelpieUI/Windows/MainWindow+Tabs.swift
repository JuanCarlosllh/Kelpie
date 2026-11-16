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
            agent: agents.live[id]?.shownState,
            isEdited: look.isEdited,
            isPreview: workspace.document(id)?.isPreview == true,
            foreground: foregrounds.names[id],
            symbol: look.symbol,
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

    func closeOthers(_ id: TabID?, force: Bool) throws(TerminalError) {
        let others = try workspace.otherTabs(of: resolve(id))
        try requireSafeToEnd(others, force: force)
        for other in others {
            end(other)
        }
        sync()
    }
}
