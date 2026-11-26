public struct SavedSpace: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case orchestrator, scratchpad, project, worktree
    }

    public let kind: Kind
    /// For a worktree, the folder of the project that owns it.
    public let folder: String?
    public let path: String?
    public let layout: PaneLayout

    public init(kind: Kind, folder: String?, path: String?, layout: PaneLayout) {
        self.kind = kind
        self.folder = folder
        self.path = path
        self.layout = layout
    }
}

public struct SavedTerminal: Codable, Equatable, Sendable {
    public let id: TerminalID
    public let session: SessionID
    public var folder: String
    public var title: String
    public var hasExited: Bool
    /// In a `LayoutRestore`, only a terminal that starts fresh keeps it, as the agent to resume.
    public var agent: SavedAgent?
    /// Missing while the tab shows its terminal, so older builds read the file unchanged.
    public var view: TabMode?

    public init(id: TerminalID, session: SessionID, folder: String, title: String, hasExited: Bool, agent: SavedAgent? = nil, view: TabMode? = nil) {
        self.id = id
        self.session = session
        self.folder = folder
        self.title = title
        self.hasExited = hasExited
        self.agent = agent
        self.view = view
    }
}

/// What the workspace does not know about a terminal.
public struct TerminalDetails: Equatable, Sendable {
    public var folder: String
    public var title: String
    public var hasExited: Bool
    public var agent: SavedAgent?
    public var view: TabMode?

    public init(folder: String, title: String, hasExited: Bool, agent: SavedAgent? = nil, view: TabMode? = nil) {
        self.folder = folder
        self.title = title
        self.hasExited = hasExited
        self.agent = agent
        self.view = view
    }
}

public struct SavedLayout: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var lastTerminalID: Int
    public var lastPaneID: Int
    public var spaces: [SavedSpace]
    public var terminals: [SavedTerminal]
    public var sidebarWidth: Double?
    public var workerColumnWidth: Double?
    /// The worker whose terminal the orchestrator's space shows in its preview, by session, since a relaunch renumbers terminals.
    public var previewedWorker: SessionID?
    public var projectOrder: ProjectOrder
    public var groupBy: SidebarGrouping
    public var documents: [SavedDocument]
    /// The folders of the spaces whose companions the user folded away. Each fold starts open.
    public var closedCompanions: [String]?

    private enum CodingKeys: String, CodingKey {
        case version, lastTerminalID, lastPaneID, spaces, terminals, sidebarWidth, workerColumnWidth, previewedWorker, projectOrder, groupBy, documents
        case closedCompanions
    }

    private struct Skipped: Decodable {
        init(from _: any Decoder) {}
    }

    public init(
        version: Int = Self.currentVersion,
        lastTerminalID: Int = 0,
        lastPaneID: Int = 0,
        spaces: [SavedSpace] = [],
        terminals: [SavedTerminal] = [],
        sidebarWidth: Double? = nil,
        workerColumnWidth: Double? = nil,
        projectOrder: ProjectOrder = .manual,
        groupBy: SidebarGrouping = .project,
        documents: [SavedDocument] = [],
    ) {
        self.version = version
        self.lastTerminalID = lastTerminalID
        self.lastPaneID = lastPaneID
        self.spaces = spaces
        self.terminals = terminals
        self.sidebarWidth = sidebarWidth
        self.workerColumnWidth = workerColumnWidth
        self.projectOrder = projectOrder
        self.groupBy = groupBy
        self.documents = documents
    }

    /// An element of `spaces` or `terminals` that fails to decode is dropped, so one corrupt entry does not lose the rest.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            version: container.decode(Int.self, forKey: .version),
            lastTerminalID: container.decode(Int.self, forKey: .lastTerminalID),
            lastPaneID: container.decode(Int.self, forKey: .lastPaneID),
            spaces: Self.lenient(container, .spaces),
            terminals: Self.lenient(container, .terminals),
            sidebarWidth: container.decodeIfPresent(Double.self, forKey: .sidebarWidth),
            workerColumnWidth: container.decodeIfPresent(Double.self, forKey: .workerColumnWidth),
            projectOrder: Self.choice(container, .projectOrder, or: .manual),
            groupBy: Self.choice(container, .groupBy, or: .project),
            documents: container.contains(.documents) ? Self.lenient(container, .documents) : [],
        )
        previewedWorker = try? container.decodeIfPresent(SessionID.self, forKey: .previewedWorker)
        closedCompanions = try? container.decodeIfPresent([String].self, forKey: .closedCompanions)
    }

    /// A value from a newer build reads as the default instead of throwing, which would move the whole layout aside.
    private static func choice<Value: RawRepresentable<String>>(
        _ container: KeyedDecodingContainer<CodingKeys>,
        _ key: CodingKeys,
        or fallback: Value,
    ) -> Value {
        (try? container.decodeIfPresent(String.self, forKey: key)).flatMap(Value.init(rawValue:)) ?? fallback
    }

    private static func lenient<Element: Decodable>(_ container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) throws -> [Element] {
        var list = try container.nestedUnkeyedContainer(forKey: key)
        var elements: [Element] = []
        while !list.isAtEnd {
            if let element = try? list.decode(Element.self) {
                elements.append(element)
            } else {
                _ = try list.decode(Skipped.self)
            }
        }
        return elements
    }
}

extension PaneLayout {
    /// Keeps the tabs whose terminal is still in `available` and claims them, so a later tab of the same terminal is dropped.
    func restored(claiming available: inout Set<TerminalID>) -> PaneLayout? {
        guard let root = root?.restored(claiming: &available) else { return nil }
        let ids = root.panes.map(\.id)
        let focused = focused.flatMap { ids.contains($0) ? $0 : nil } ?? ids[0]
        let zoomed = root.isSplit ? zoomed.flatMap { ids.contains($0) ? $0 : nil } : nil
        return PaneLayout(root: root, focused: focused, zoomed: zoomed)
    }
}

extension PaneNode {
    private static let ratios = 0.1 ... 0.9

    func restored(claiming available: inout Set<TerminalID>) -> PaneNode? {
        switch self {
        case let .pane(pane):
            let tabs = pane.tabs.filter { available.remove($0) != nil }
            guard let first = tabs.first else { return nil }
            return .pane(Pane(id: pane.id, tabs: tabs, selected: tabs.contains(pane.selected) ? pane.selected : first))
        case let .split(direction, ratio, first, second):
            let first = first.restored(claiming: &available)
            let second = second.restored(claiming: &available)
            guard let first, let second else { return first ?? second }
            return .split(direction, ratio: Self.ratios.contains(ratio) ? ratio : 0.5, first: first, second: second)
        }
    }
}

public extension SavedLayout {
    /// True when terminals, sessions, agents to resume or the tab membership of panes changed, so the file must be written at once.
    func needsImmediateSave(from previous: SavedLayout) -> Bool {
        sessionPairs != previous.sessionPairs || spaceKeys != previous.spaceKeys || membership != previous.membership
            || agents != previous.agents
    }

    private var agents: [TerminalID: SavedAgent] {
        Dictionary(terminals.compactMap { terminal in terminal.agent.map { (terminal.id, $0) } }) { first, _ in first }
    }

    private var sessionPairs: Set<SessionPair> {
        Set(terminals.map { SessionPair(id: $0.id, session: $0.session) })
    }

    private var spaceKeys: Set<SpaceKey> {
        Set(spaces.map { SpaceKey(kind: $0.kind, folder: $0.folder, path: $0.path) })
    }

    private var membership: [[PaneTabs]] {
        spaces.map { $0.layout.panes.map { PaneTabs(id: $0.id, tabs: $0.tabs) } }
    }
}

private struct SessionPair: Hashable {
    let id: TerminalID
    let session: SessionID
}

private struct SpaceKey: Hashable {
    let kind: SavedSpace.Kind
    let folder: String?
    let path: String?
}

private struct PaneTabs: Equatable {
    let id: PaneID
    let tabs: [TerminalID]
}
