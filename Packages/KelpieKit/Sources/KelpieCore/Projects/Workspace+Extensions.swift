public extension Workspace {
    /// Extensions see as active the browser tab the user is in: the focused tab, else the one they knew, else a pane's selected tab,
    /// and only one the selected space shows.
    func activeBrowser(among browsers: Set<TabID>, knownActive: TabID?) -> TabID? {
        let layout = layout(of: selected)
        let shown = Set(layout.terminals)
        let candidates = [focusedTerminal, knownActive].compactMap(\.self) + layout.panes.map(\.selected)
        return candidates.first { shown.contains($0) && browsers.contains($0) }
    }
}
