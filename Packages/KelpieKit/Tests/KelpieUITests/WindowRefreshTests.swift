@testable import KelpieUI
import Testing

struct WindowRefreshTests {
    @Test func theSummaryListsRunsThenEachSourceThatAsked() {
        var counts = RefreshCounts()
        counts.ask(.terminal)
        counts.ask(.agent)
        counts.ask(.terminal)
        counts.run()
        #expect(counts.summary == "runs 1, terminal 2, agent 1")
    }

    @MainActor
    @Test func aRefreshCountsItsSourceAndItsRun() {
        let refresh = WindowRefresh()
        refresh.ask(.resize)
        refresh.began()
        #expect(refresh.counts.asked == [.resize: 1])
        #expect(refresh.counts.runs == 1)
    }
}
