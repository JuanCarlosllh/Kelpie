import KelpieCore
import Observation
import SwiftUI

struct TerminalTab: Identifiable, Equatable {
    let id: TerminalID
    let title: String
    let hasExited: Bool
}

@MainActor
@Observable
final class WorkspaceModel {
    var projects: [Project] = []
    var selected = Space.scratchpad
    var missing: Set<ProjectID> = []
    var tabs: [TerminalTab] = []
    var selectedTab: TerminalID?
    @ObservationIgnored var run: (CommandDescriptor, [String: String]) -> Void = { _, _ in }
    @ObservationIgnored var addProject: () -> Void = {}
}

struct MainView: View {
    let model: WorkspaceModel
    let stack: TerminalStack

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            VStack(spacing: 0) {
                if !model.tabs.isEmpty {
                    TerminalTabs(model: model)
                    Divider()
                }
                TerminalStackPane(stack: stack)
                    .overlay {
                        if model.tabs.isEmpty {
                            ContentUnavailableView(
                                "No Terminals",
                                systemImage: "pawprint",
                                description: Text("Open a terminal here with Command-T."),
                            )
                        }
                    }
            }
        }
        .frame(minWidth: 720, minHeight: 440)
    }
}
