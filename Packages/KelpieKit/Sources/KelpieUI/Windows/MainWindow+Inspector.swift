import KelpieCore
import SwiftUI

extension MainWindow {
    func toggleInspector() {
        if !model.isInspectorPresented { makeRoomForInspector() }
        withAnimation { model.isInspectorPresented.toggle() }
    }

    func showInspector(_ section: InspectorSection) {
        model.inspectorSection = section
        if !model.isInspectorPresented { toggleInspector() }
    }

    /// The split views do not grow the window, so a narrow one would push the sidebar out of view.
    private func makeRoomForInspector() {
        guard let screen = window.screen?.visibleFrame else { return }
        let inspector = window.contentView.flatMap(Inspector.splitItem(in:)).map { Double($0.viewController.view.frame.width) }
        let room = InspectorRoom(
            window: window.frame,
            screen: screen,
            sidebar: model.isSidebarVisible ? sidebarSplit?.columnWidth : nil,
            inspector: inspector ?? Inspector.standardWidth,
        )
        if room.hidesSidebar { toggleSidebar() }
        if room.frame != window.frame { window.setFrame(room.frame, display: true) }
    }
}
