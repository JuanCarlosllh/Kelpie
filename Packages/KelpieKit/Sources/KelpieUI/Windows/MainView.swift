import KelpieCore
import Observation
import SwiftUI

struct TerminalTab: Identifiable, Equatable {
    let id: TerminalID
    let title: String
    let hasExited: Bool
}

struct PaneStrip: Equatable {
    let tabs: [TerminalTab]
    let selected: TerminalID
    let isFocused: Bool
}

@MainActor
@Observable
final class WorkspaceModel {
    var projects: [Project] = []
    var selected = Space.scratchpad
    var missing: Set<ProjectID> = []
    var panes: [PaneID: PaneStrip] = [:]
    @ObservationIgnored weak var window: MainWindow?

    func run(_ descriptor: CommandDescriptor, _ arguments: [String: String] = [:]) {
        window?.run(descriptor, arguments)
    }

    func addProject() {
        window?.chooseProject()
    }

    func resize(_ divider: SplitDivider, ratio: Double) {
        window?.resize(pane: divider.pane, toward: divider.side, ratio: ratio)
    }
}

struct MainView: View {
    let model: WorkspaceModel
    let stack: TerminalStack

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            TerminalStackPane(stack: stack)
                .overlay {
                    if model.panes.isEmpty {
                        ContentUnavailableView(
                            "No Terminals",
                            systemImage: "pawprint",
                            description: Text("Open a terminal here with Command-T."),
                        )
                    }
                }
        }
        .frame(minWidth: 720, minHeight: 440)
    }
}
