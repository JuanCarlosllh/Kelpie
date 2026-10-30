/// A bell or a finished command in a tab the user cannot see, kept until the tab is on screen.
public struct TerminalActivity: Equatable, Sendable {
    public private(set) var terminals: Set<TerminalID> = []

    public init() {}

    public mutating func note(_ terminal: TerminalID, in workspace: Workspace) {
        guard workspace.space(of: terminal) != nil, !workspace.shownTerminals.contains(terminal) else { return }
        terminals.insert(terminal)
    }

    public mutating func forgetSeen(in workspace: Workspace) {
        let shown = workspace.shownTerminals
        terminals = terminals.filter { workspace.space(of: $0) != nil && !shown.contains($0) }
    }
}

public extension Workspace {
    /// The selected tab of each pane of the selected space. A zoomed pane hides the others.
    var shownTerminals: Set<TerminalID> {
        let layout = layout(of: selected)
        let panes = layout.zoomed.flatMap(layout.pane).map { [$0] } ?? layout.panes
        return Set(panes.map(\.selected))
    }

    func otherTabs(of terminal: TerminalID) -> [TerminalID] {
        guard let space = space(of: terminal) else { return [] }
        return layout(of: space).pane(of: terminal)?.tabs.filter { $0 != terminal } ?? []
    }
}
