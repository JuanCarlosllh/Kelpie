import AppKit
import KelpieCore
import KelpieTerminal

@MainActor
final class TerminalContent: TabContent {
    let view: NSView
    private let id: TerminalID
    private let terminals: GhosttyTerminals

    init(id: TerminalID, view: NSView, terminals: GhosttyTerminals) {
        self.id = id
        self.view = view
        self.terminals = terminals
    }

    var focusTarget: NSView {
        view
    }

    var look: TabLook {
        let status = terminals.status(of: id)
        return TabLook(title: status?.title ?? "Terminal", exitCode: status?.exitCode)
    }

    func text() throws(TerminalError) -> String {
        try terminals.text(of: id)
    }

    func end() {
        try? terminals.close(id)
    }
}
