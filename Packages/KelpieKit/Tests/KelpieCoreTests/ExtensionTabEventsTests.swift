@testable import KelpieCore
import Testing

struct ExtensionTabEventsTests {
    private typealias Snapshot = ExtensionTabEvents.Snapshot
    private func tabs(_ ids: Int...) -> [TabID] {
        ids.map { TabID(rawValue: $0) }
    }

    @Test("Catches: an event sent on every sync, so tabs.onUpdated listeners run in a loop")
    func nothingChangedSendsNothing() {
        let snapshot = Snapshot(tabs: tabs(1, 2), active: TabID(rawValue: 2))

        #expect(ExtensionTabEvents.events(from: snapshot, to: snapshot).isEmpty)
    }

    @Test("Catches: a closed tab reported after the opened one, so an extension that reuses ids sees its new tab vanish")
    func closesComeBeforeOpensAndActivationLast() {
        let events = ExtensionTabEvents.events(
            from: Snapshot(tabs: tabs(1, 2), active: TabID(rawValue: 2)), to: Snapshot(tabs: tabs(1, 3), active: TabID(rawValue: 3)),
        )

        #expect(events == [.close(TabID(rawValue: 2)), .open(TabID(rawValue: 3)), .activate(TabID(rawValue: 3), previous: TabID(rawValue: 2))])
    }

    @Test("Catches: one dragged tab reported as every tab moving, or a move hidden by a close before it", arguments: [
        ([1, 2, 3], [2, 3, 1], [(1, 0)]),
        ([1, 2, 3], [3, 1, 2], [(3, 2)]),
        ([1, 2, 3, 4], [1, 3, 4, 2], [(2, 1)]),
        ([1, 2, 3, 4, 5], [1, 5, 3, 4], [(5, 4)]),
        ([1, 2, 3], [1, 2, 3, 4], []),
    ])
    func onlyTheDraggedTabMoves(old: [Int], new: [Int], moved: [(Int, Int)]) {
        let events = ExtensionTabEvents.events(from: Snapshot(tabs: old.map(TabID.init)), to: Snapshot(tabs: new.map(TabID.init)))

        #expect(events.filter { if case .move = $0 { true } else { false } } == moved.map { .move(TabID(rawValue: $0.0), from: $0.1) })
    }

    @Test func leavingTheLastBrowserTabActivatesNone() {
        let events = ExtensionTabEvents.events(from: Snapshot(tabs: tabs(1), active: TabID(rawValue: 1)), to: Snapshot(tabs: tabs(1)))

        #expect(events == [.activate(nil, previous: TabID(rawValue: 1))])
    }

    @Test("Catches: tabs.onUpdated silent on a title or URL change, or sent for a tab whose page did not change")
    func aChangedPageIsAnUpdate() {
        let page = ExtensionTabEvents.Page(title: "A", url: "https://a.example/", isLoading: false)
        var moved = page
        moved.title = "B"
        moved.isLoading = true
        let old = Snapshot(tabs: tabs(1, 2), pages: [TabID(rawValue: 1): page, TabID(rawValue: 2): page])
        let new = Snapshot(tabs: tabs(1, 2), pages: [TabID(rawValue: 1): moved, TabID(rawValue: 2): page])

        #expect(ExtensionTabEvents.events(from: old, to: new) == [.update(TabID(rawValue: 1), [.title, .loading])])
    }

    @Test("Catches: an update reported for a tab that opened or closed in the same sync, so an extension hears of a tab it has no adapter for")
    func openedAndClosedTabsReportNoUpdate() {
        let page = ExtensionTabEvents.Page(title: "A", url: "https://a.example/", isLoading: false)
        var other = page
        other.title = "B"
        other.isLoading = true
        let old = Snapshot(tabs: tabs(1, 2), pages: [TabID(rawValue: 1): page, TabID(rawValue: 2): page])
        let new = Snapshot(tabs: tabs(1, 3), pages: [TabID(rawValue: 1): page, TabID(rawValue: 3): other])

        #expect(ExtensionTabEvents.events(from: old, to: new) == [.close(TabID(rawValue: 2)), .open(TabID(rawValue: 3))])
    }

    @Test("Catches: a page that moves to another URL without a new title never reaching tabs.onUpdated")
    func aURLChangeAloneIsAnUpdate() {
        let page = ExtensionTabEvents.Page(title: "A", url: "https://a.example/", isLoading: false)
        var moved = page
        moved.url = "https://a.example/next"

        let events = ExtensionTabEvents.events(
            from: Snapshot(tabs: tabs(1), pages: [TabID(rawValue: 1): page]), to: Snapshot(tabs: tabs(1), pages: [TabID(rawValue: 1): moved]),
        )

        #expect(events == [.update(TabID(rawValue: 1), [.url])])
    }
}
