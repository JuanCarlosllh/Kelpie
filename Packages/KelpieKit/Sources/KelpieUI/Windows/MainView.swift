import KelpieCore
import Observation
import SwiftUI

@MainActor
@Observable
final class WorkspaceModel {
    var workspace = Workspace()
}

struct MainView: View {
    let model: WorkspaceModel
    let stack: TerminalStack

    var body: some View {
        NavigationSplitView {
            List {}
                .overlay {
                    ContentUnavailableView("No Worktrees", systemImage: "arrow.triangle.branch")
                }
                .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            TerminalStackPane(stack: stack)
                .overlay {
                    if model.workspace.focusedTerminal == nil {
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
