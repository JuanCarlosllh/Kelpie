/// What extensions hear about browser tabs, from two snapshots taken after each change of the window.
public enum ExtensionTabEvents {
    public struct Page: Equatable, Sendable {
        public var title: String
        public var url: String
        public var isLoading: Bool

        public init(title: String, url: String, isLoading: Bool) {
            self.title = title
            self.url = url
            self.isLoading = isLoading
        }
    }

    public struct Snapshot: Equatable, Sendable {
        public var tabs: [TabID]
        public var active: TabID?
        public var pages: [TabID: Page]

        public init(tabs: [TabID] = [], active: TabID? = nil, pages: [TabID: Page] = [:]) {
            self.tabs = tabs
            self.active = active
            self.pages = pages
        }
    }

    public enum Change: Hashable, Sendable {
        case title, url, loading
    }

    public enum Event: Equatable, Sendable {
        case open(TabID)
        case close(TabID)
        case activate(TabID?, previous: TabID?)
        case move(TabID, from: Int)
        case update(TabID, Set<Change>)
    }

    public static func events(from old: Snapshot, to new: Snapshot) -> [Event] {
        let closed = old.tabs.filter { !new.tabs.contains($0) }
        let opened = new.tabs.filter { !old.tabs.contains($0) }
        let activation = old.active != new.active ? [Event.activate(new.active, previous: old.active)] : []
        let updates = new.tabs.filter(old.tabs.contains).compactMap { id in
            changes(from: old.pages[id], to: new.pages[id]).map { Event.update(id, $0) }
        }
        return closed.map(Event.close) + opened.map(Event.open) + moves(from: old.tabs, to: new.tabs) + updates + activation
    }

    private static func changes(from old: Page?, to new: Page?) -> Set<Change>? {
        guard let old, let new else { return nil }
        let changed = Set<Change>([old.title != new.title ? .title : nil, old.url != new.url ? .url : nil, old.isLoading != new.isLoading ? .loading : nil]
            .compactMap(\.self))
        return changed.isEmpty ? nil : changed
    }

    /// Only tabs off the longest run that kept its order moved, so dragging one tab reports one move, as Chrome does.
    private static func moves(from old: [TabID], to new: [TabID]) -> [Event] {
        let kept = new.filter(old.contains)
        let positions = kept.compactMap { old.firstIndex(of: $0) }
        var best = Array(repeating: 1, count: positions.count)
        var previous = Array(repeating: -1, count: positions.count)
        for index in positions.indices {
            for earlier in 0 ..< index where positions[earlier] < positions[index] && best[earlier] + 1 > best[index] {
                best[index] = best[earlier] + 1
                previous[index] = earlier
            }
        }
        var stayed = Set<Int>()
        var cursor = best.indices.max { best[$0] < best[$1] } ?? -1
        while cursor >= 0 {
            stayed.insert(cursor)
            cursor = previous[cursor]
        }
        return positions.indices.filter { !stayed.contains($0) }.map { Event.move(kept[$0], from: positions[$0]) }
    }
}
