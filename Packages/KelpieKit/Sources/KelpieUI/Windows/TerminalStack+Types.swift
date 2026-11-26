import AppKit
import KelpieCore
import SwiftUI

extension TerminalStack {
    /// The orchestrator's workers at one edge, with the preview of one of them when it shows.
    struct Column {
        var placement: WorkerPlacement
        /// The saved width, which the stack keeps within the column's range.
        var width: Double?
        /// Nil while the column lists the workers.
        var preview: Guest?
    }

    /// A terminal of another space shown in the worker column, such as a worker's in the orchestrator's space. It stays this stack's subview.
    struct Guest {
        static let headerHeight = 98.0

        /// Nil while the preview shows something other than the terminal.
        let surface: NSView?
        var prompt: AgentPrompt?
        var terminal: TabID?
    }

    enum Page {
        case list, preview
    }

    struct DividerKey: Hashable {
        let pane: PaneID
        let direction: SplitDirection
    }
}

extension CGRect {
    /// A strip below a split shares the gap above it.
    func stripHeight(in bounds: CGRect) -> Double {
        TerminalStack.stripHeight - (minY <= bounds.minY ? 0 : PaneLayout.gap / 2)
    }
}

struct TerminalStackPane: NSViewRepresentable {
    let stack: TerminalStack

    func makeNSView(context _: Context) -> TerminalStack {
        stack
    }

    func updateNSView(_: TerminalStack, context _: Context) {}
}
