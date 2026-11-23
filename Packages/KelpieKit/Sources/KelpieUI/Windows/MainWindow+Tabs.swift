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
            mode: TabModes.hasConversation(agents.live[id]) ? tabModes.choice(of: id) : nil,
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

    /// A tab that shows its conversation gives the keys to its field, never to its hidden terminal.
    func focusTerminal() {
        guard let terminal = workspace.focusedTerminal else { return }
        if workspace.selected != .orchestrator, shows(terminal) == .conversation {
            conversation(of: terminal).focusRequest += 1
            return
        }
        guard let view = tabs.content(of: terminal)?.focusTarget else { return }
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
