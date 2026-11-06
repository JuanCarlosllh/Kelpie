public struct TabPlace: Equatable, Sendable {
    public let space: Space
    public let pane: PaneID
    public let isSelected: Bool

    public init(space: Space, pane: PaneID, isSelected: Bool) {
        self.space = space
        self.pane = pane
        self.isSelected = isSelected
    }
}

public extension Workspace {
    /// Extensions see as active the browser tab the user is in: the focused tab, else the one they knew, else a pane's selected tab,
    /// and only one the selected space shows.
    func activeBrowser(among browsers: Set<TabID>, knownActive: TabID?) -> TabID? {
        let layout = layout(of: selected)
        let shown = Set(layout.terminals)
        let candidates = [focusedTerminal, knownActive].compactMap(\.self) + layout.panes.map(\.selected)
        return candidates.first { shown.contains($0) && browsers.contains($0) }
    }

    func place(of id: TabID) -> TabPlace? {
        guard let space = space(of: id), let pane = layout(of: space).pane(of: id) else { return nil }
        return TabPlace(space: space, pane: pane.id, isSelected: pane.selected == id)
    }

    /// An extension page that an update closed comes back where it was, or in the selected space once its own is gone,
    /// and the user stays in the space and the tab they were in.
    mutating func restore(_ id: TabID, at place: TabPlace?) {
        let space = place.map(\.space).flatMap { contains($0) && !isDeleting($0) ? $0 : nil } ?? selected
        edit(space) { layout, newPane in layout.restore(id, in: place?.pane, selected: place?.isSelected == true, newPane: newPane) }
    }
}
