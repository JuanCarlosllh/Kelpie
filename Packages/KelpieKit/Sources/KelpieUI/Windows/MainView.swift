import AppKit
import KelpieCore
import Observation
import SwiftUI

@MainActor
@Observable
final class WindowContent {
    var terminal: TerminalID?
    var view: NSView?
}

struct MainView: View {
    let content: WindowContent

    var body: some View {
        NavigationSplitView {
            List {}
                .overlay {
                    ContentUnavailableView("No Worktrees", systemImage: "arrow.triangle.branch")
                }
                .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            if let view = content.view {
                TerminalPane(view: view)
            } else {
                ContentUnavailableView(
                    "Nothing Selected",
                    systemImage: "pawprint",
                    description: Text("Worktrees and their agents will appear here."),
                )
            }
        }
        .frame(minWidth: 720, minHeight: 440)
    }
}

struct TerminalPane: NSViewRepresentable {
    let view: NSView

    func makeNSView(context _: Context) -> NSView {
        NSView()
    }

    func updateNSView(_ container: NSView, context _: Context) {
        guard view.superview !== container else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        view.frame = container.bounds
        view.autoresizingMask = [.width, .height]
        container.addSubview(view)
        view.window?.makeFirstResponder(view)
    }
}
