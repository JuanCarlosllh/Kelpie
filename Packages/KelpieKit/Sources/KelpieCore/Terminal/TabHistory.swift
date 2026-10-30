/// The tabs the user was in, across all spaces, as in a browser. Closed tabs drop out.
public struct TabHistory: Equatable, Sendable {
    static let limit = 100
    public private(set) var tabs: [TerminalID] = []
    /// `tabs.count` while the selected space has no tab.
    private var index = 0

    public init() {}

    public var canGoBack: Bool {
        index > 0
    }

    public var canGoForward: Bool {
        index + 1 < tabs.count
    }

    /// A tab reached by Back or Forward is already the current entry, so it adds nothing.
    public mutating func follow(_ workspace: Workspace) {
        forgetClosed(in: workspace)
        guard let focused = workspace.focusedTerminal else {
            tabs = Array(tabs.prefix(index + 1))
            index = tabs.count
            return
        }
        guard !tabs.indices.contains(index) || tabs[index] != focused else { return }
        tabs = Array((tabs.prefix(index + 1) + [focused]).suffix(Self.limit))
        index = tabs.count - 1
    }

    public mutating func goBack() -> TerminalID? {
        guard canGoBack else { return nil }
        index -= 1
        return tabs[index]
    }

    public mutating func goForward() -> TerminalID? {
        guard canGoForward else { return nil }
        index += 1
        return tabs[index]
    }

    /// When the current entry closes, the one before it becomes current, so the visit to the heir drops the forward entries.
    private mutating func forgetClosed(in workspace: Workspace) {
        let isAway = index == tabs.count
        var kept: [TerminalID] = []
        var current = 0
        for (offset, tab) in tabs.enumerated() {
            if workspace.space(of: tab) != nil, kept.last != tab { kept.append(tab) }
            if offset == index { current = max(kept.count - 1, 0) }
        }
        tabs = kept
        index = isAway ? kept.count : min(current, kept.count)
    }
}
