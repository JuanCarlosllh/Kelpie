import Foundation
import KelpieCore
@testable import KelpieUI
import Observation
import Testing

struct WindowRefreshTests {
    @Test func theSummaryListsRunsThenEachSourceThatAsked() {
        var counts = RefreshCounts()
        counts.ask(.terminal)
        counts.ask(.agent)
        counts.ask(.terminal)
        counts.run(taking: .microseconds(2500))
        #expect(counts.summary == "runs 1 in 2.5 ms, terminal 2, agent 1")
    }

    @MainActor
    @Test func eventsInOneBurstShareOneRefresh() async {
        let refresh = WindowRefresh()
        var runs = 0
        refresh.run = { [unowned refresh] in
            runs += 1
            refresh.began()
        }
        for _ in 0 ..< 5 { refresh.schedule(.terminal) }
        #expect(runs == 0)
        while refresh.isPending { await Task.yield() }
        #expect(runs == 1)
        #expect(refresh.counts.asked == [.terminal: 5])
    }

    @MainActor
    @Test func anEventSoonAfterARefreshWaitsForTheRestOfTheInterval() {
        let start = ContinuousClock.now
        #expect(WindowRefresh.wait(since: nil, at: start) == .zero)
        #expect(WindowRefresh.wait(since: start, at: start + .milliseconds(10)) == WindowRefresh.interval - .milliseconds(10))
        #expect(WindowRefresh.wait(since: start, at: start + .seconds(1)) == .zero)
    }

    @MainActor
    @Test func aCommandRefreshesAtOnceSoThePendingRefreshNeverRuns() async throws {
        let refresh = WindowRefresh()
        var runs = 0
        refresh.run = { runs += 1 }
        refresh.schedule(.agent)
        refresh.began()
        try await Task.sleep(for: WindowRefresh.interval * 4)
        #expect(runs == 0)
    }

    @MainActor
    @Test func aReaderRunsThePendingRefreshFirstAndOnlyOnce() {
        let refresh = WindowRefresh()
        var runs = 0
        refresh.run = { runs += 1 }
        refresh.flush()
        #expect(runs == 0)
        refresh.schedule(.tab)
        refresh.flush()
        refresh.flush()
        #expect(runs == 1)
    }

    @MainActor
    @Test func aRefreshCountsItsSourceAndItsRun() {
        let refresh = WindowRefresh()
        refresh.ask(.resize)
        refresh.began()
        refresh.ended()
        #expect(refresh.counts.asked == [.resize: 1])
        #expect(refresh.counts.runs == 1)
    }
}

@MainActor
struct ControlPanelObservationTests {
    private let model = WorkspaceModel()

    private func changes(_ read: @escaping () -> Void, when change: () -> Void) -> Bool {
        let changed = Flag()
        withObservationTracking(read) { changed.isSet = true }
        change()
        return changed.isSet
    }

    @Test func aToolStartOnTheBoardLeavesAViewThatOnlyAsksWhetherTheBoardShowsAlone() {
        let model = model
        let redraws = changes { _ = model.isControlPanelShown } when: {
            model.controlPanel.activity.note(Date(timeIntervalSince1970: 10), for: TerminalID(rawValue: 1))
        }
        #expect(!redraws)
    }

    @Test func showingTheBoardReachesThatView() {
        let model = model
        let redraws = changes { _ = model.isControlPanelShown } when: { model.controlPanel.isShown = true }
        #expect(redraws)
        #expect(model.isControlPanelShown)
    }
}

private final class Flag: @unchecked Sendable {
    var isSet = false
}
