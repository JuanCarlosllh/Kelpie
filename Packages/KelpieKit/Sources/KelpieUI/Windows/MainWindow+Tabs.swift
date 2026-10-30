import KelpieCore
import SwiftUI

extension MainWindow {
    func noteActivity(_ id: TerminalID) {
        activity.note(id, in: workspace)
    }

    func toggleSidebar() {
        withAnimation { model.sidebar = model.isSidebarVisible ? .detailOnly : .all }
    }

    func closeOthers(_ id: TerminalID?) throws(TerminalError) {
        for other in try workspace.otherTabs(of: resolve(id)) {
            try? end(other)
        }
        sync()
    }
}
