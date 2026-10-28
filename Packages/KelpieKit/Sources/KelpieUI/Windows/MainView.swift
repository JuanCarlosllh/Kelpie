import SwiftUI

struct MainView: View {
    var body: some View {
        NavigationSplitView {
            List {}
                .overlay {
                    ContentUnavailableView("No Worktrees", systemImage: "arrow.triangle.branch")
                }
                .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            ContentUnavailableView(
                "Nothing Selected",
                systemImage: "pawprint",
                description: Text("Worktrees and their agents will appear here."),
            )
        }
        .frame(minWidth: 720, minHeight: 440)
    }
}
