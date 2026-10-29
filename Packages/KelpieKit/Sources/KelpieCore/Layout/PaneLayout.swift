public struct PaneLayout: Equatable, Sendable {
    public private(set) var root: PaneNode?
    public private(set) var focused: PaneID?
    public private(set) var zoomed: PaneID?

    public init() {}

    init(root: PaneNode?, focused: PaneID?, zoomed: PaneID? = nil) {
        self.root = root
        self.focused = focused
        self.zoomed = zoomed
    }

    public var panes: [Pane] {
        root?.panes ?? []
    }

    public var terminals: [TerminalID] {
        panes.flatMap(\.tabs)
    }

    public var focusedTerminal: TerminalID? {
        focused.flatMap(pane)?.selected
    }

    public func pane(_ id: PaneID) -> Pane? {
        panes.first { $0.id == id }
    }

    public func pane(of terminal: TerminalID) -> Pane? {
        panes.first { $0.tabs.contains(terminal) }
    }

    public mutating func open(_ terminal: TerminalID, in pane: PaneID? = nil, newPane: () -> PaneID) throws(CommandError) {
        guard let root else {
            if let pane { throw .invalidArguments("no pane \(pane.rawValue)") }
            let first = Pane(id: newPane(), terminal: terminal)
            root = .pane(first)
            moveFocus(to: first.id)
            return
        }
        let target = try existing(pane ?? focused)
        self.root = root.updating(target) { $0.insert(terminal, at: nil) }
        moveFocus(to: target)
    }

    public mutating func split(_ pane: PaneID?, side: Side, with terminal: TerminalID, newPane: () -> PaneID) throws(CommandError) {
        guard root != nil || pane != nil else {
            return try open(terminal, newPane: newPane)
        }
        let target = try existing(pane ?? focused)
        if let source = self.pane(of: terminal) {
            guard source.id != target || source.tabs.count > 1 else {
                throw .invalidArguments("terminal \(terminal.rawValue) is the only tab of pane \(target.rawValue)")
            }
            remove(terminal)
        }
        let added = Pane(id: newPane(), terminal: terminal)
        root = root?.replacing(target) { old in
            .split(side.direction, ratio: 0.5, first: side.comesFirst ? .pane(added) : .pane(old), second: side.comesFirst ? .pane(old) : .pane(added))
        }
        zoomed = nil
        moveFocus(to: added.id)
    }

    public mutating func move(_ terminal: TerminalID, to pane: PaneID, index: Int?) throws(CommandError) {
        guard let source = self.pane(of: terminal) else { throw .invalidArguments("no terminal \(terminal.rawValue)") }
        let target = try existing(pane)
        if source.id != target { remove(terminal) }
        root = root?.updating(target) { $0.insert(terminal, at: index) }
        moveFocus(to: target)
    }

    public mutating func remove(_ terminal: TerminalID) {
        guard let root, let source = pane(of: terminal) else { return }
        if let rest = source.removing(terminal) {
            self.root = root.replacing(source.id) { _ in .pane(rest) }
            return
        }
        let (node, heir) = root.removing(source.id)
        self.root = node
        if focused == source.id { focused = heir }
        if zoomed == source.id || node?.isSplit != true { zoomed = nil }
    }

    public mutating func select(_ terminal: TerminalID) throws(CommandError) {
        guard let source = pane(of: terminal) else { throw .invalidArguments("no terminal \(terminal.rawValue)") }
        root = root?.updating(source.id) { $0.select(terminal) }
        moveFocus(to: source.id)
    }

    public mutating func selectTab(offset: Int) {
        guard let focused, let pane = pane(focused), let index = pane.tabs.firstIndex(of: pane.selected) else { return }
        let count = pane.tabs.count
        let next = pane.tabs[((index + offset) % count + count) % count]
        root = root?.updating(focused) { $0.select(next) }
    }

    public mutating func toggleZoom(_ pane: PaneID?) throws(CommandError) {
        let target = try existing(pane ?? focused)
        guard zoomed != target else {
            zoomed = nil
            return
        }
        guard root?.isSplit == true else { return }
        focused = target
        zoomed = target
    }

    public mutating func equalize() {
        root = root?.equalized()
    }

    mutating func replaceRoot(_ node: PaneNode) {
        root = node
    }

    mutating func moveFocus(to id: PaneID) {
        if zoomed != id { zoomed = nil }
        focused = id
    }

    func existing(_ id: PaneID?) throws(CommandError) -> PaneID {
        guard let id else { throw .invalidArguments("there is no pane") }
        guard pane(id) != nil else { throw .invalidArguments("no pane \(id.rawValue)") }
        return id
    }
}
