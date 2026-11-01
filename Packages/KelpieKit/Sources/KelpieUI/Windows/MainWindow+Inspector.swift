import KelpieCore
import SwiftUI

extension MainWindow {
    func toggleInspector() {
        withAnimation { model.isInspectorPresented.toggle() }
    }

    func showInspector(_ section: InspectorSection) {
        model.inspectorSection = section
        if !model.isInspectorPresented { toggleInspector() }
    }
}
