public struct Pane: Equatable, Sendable {
    public let id: PaneID
    public private(set) var tabs: [TerminalID]
    public private(set) var selected: TerminalID

    public init(id: PaneID, tabs: [TerminalID], selected: TerminalID) {
        self.id = id
        self.tabs = tabs
        self.selected = selected
    }

    init(id: PaneID, terminal: TerminalID) {
        self.init(id: id, tabs: [terminal], selected: terminal)
    }

    mutating func insert(_ terminal: TerminalID, at index: Int?) {
        tabs.removeAll { $0 == terminal }
        tabs.insert(terminal, at: min(index ?? tabs.count, tabs.count))
        selected = terminal
    }

    mutating func select(_ terminal: TerminalID) {
        if tabs.contains(terminal) { selected = terminal }
    }

    func removing(_ terminal: TerminalID) -> Pane? {
        guard let index = tabs.firstIndex(of: terminal) else { return self }
        var rest = self
        rest.tabs.remove(at: index)
        guard !rest.tabs.isEmpty else { return nil }
        if selected == terminal {
            rest.selected = rest.tabs[min(index, rest.tabs.count - 1)]
        }
        return rest
    }
}
