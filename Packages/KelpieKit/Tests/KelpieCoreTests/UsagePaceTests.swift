import Foundation
import KelpieCore
import Testing

struct UsagePaceTests {
    /// 13:00 UTC, so the session window runs from 08:00.
    private let reset = Date(timeIntervalSince1970: 1_794_229_200)

    private func at(hours: Double) -> Date {
        reset.addingTimeInterval(-5 * 3600 + hours * 3600)
    }

    @Test func halfwayAtAQuarterEndsNearHalf() throws {
        let pace = try #require(UsagePace(UsageWindow(fraction: 0.25, resetsAt: reset), period: .session, now: at(hours: 2.5)))
        #expect(pace.elapsed == 0.5)
        #expect(pace.forecast == .ends(near: 0.5))
    }

    @Test func aFastPaceReachesTheLimitBeforeTheReset() throws {
        let pace = try #require(UsagePace(UsageWindow(fraction: 0.6, resetsAt: reset), period: .session, now: at(hours: 2.5)))
        guard case let .full(when) = pace.forecast else { Issue.record("expected a full forecast"); return }
        #expect(abs(when.timeIntervalSince(at(hours: 5 / 1.2))) < 1)
    }

    @Test func earlyInTheWindowThereIsNoForecast() throws {
        let pace = try #require(UsagePace(UsageWindow(fraction: 0.2, resetsAt: reset), period: .session, now: at(hours: 0.3)))
        #expect(pace.forecast == nil)
    }

    @Test func aFullLimitIsReachedWhateverTheTime() throws {
        let pace = try #require(UsagePace(UsageWindow(fraction: 1, resetsAt: reset), period: .session, now: at(hours: 0.1)))
        #expect(pace.forecast == .reached)
    }

    @Test func aWindowWithoutResetHasNoPace() {
        #expect(UsagePace(UsageWindow(fraction: 0.5, resetsAt: nil), period: .week, now: reset) == nil)
    }

    @Test func theTabArgumentIsCheckedAndOptional() throws {
        #expect(try UsageTab.target(in: [:]) == nil)
        #expect(try UsageTab.target(in: ["tab": "history"]) == .history)
        #expect(throws: CommandError.self) { try UsageTab.target(in: ["tab": "later"]) }
        #expect(throws: CommandError.self) { try UsageTab.target(in: ["window": "1"]) }
    }
}

struct UsageHistoryTests {
    private let reset = Date(timeIntervalSince1970: 1_794_229_200)

    private func usage(session: Double?, week: Double?) -> ClaudeUsage {
        ClaudeUsage(session: session.map { UsageWindow(fraction: $0, resetsAt: reset) }, week: week.map { UsageWindow(fraction: $0, resetsAt: reset) })
    }

    @Test func aReadSoonAfterAnotherReplacesIt() {
        var history = UsageHistory()
        history.record(usage(session: 0.1, week: 0.01), at: reset)
        history.record(usage(session: 0.2, week: 0.02), at: reset.addingTimeInterval(60))
        #expect(history.samples.map(\.session) == [0.2])
        history.record(usage(session: 0.3, week: 0.03), at: reset.addingTimeInterval(400))
        #expect(history.samples.map(\.session) == [0.2, 0.3])
    }

    @Test func oldReadsAndEmptyReadsAreDropped() {
        var history = UsageHistory()
        history.record(usage(session: 0.1, week: nil), at: reset)
        history.record(usage(session: nil, week: nil), at: reset.addingTimeInterval(600))
        history.record(usage(session: 0.2, week: nil), at: reset.addingTimeInterval(UsageHistory.kept + 1))
        #expect(history.samples.map(\.session) == [0.2])
    }

    @Test func theSessionSeriesStartsAtZeroAndSkipsTheLastWindow() {
        let start = reset.addingTimeInterval(-5 * 3600)
        let history = UsageHistory(samples: [
            UsageSample(date: start.addingTimeInterval(-60), session: 0.9, week: nil),
            UsageSample(date: start.addingTimeInterval(3600), session: 0.2, week: nil),
            UsageSample(date: start.addingTimeInterval(7200), session: 0.35, week: nil),
        ])
        let points = history.sessionSeries(for: UsageWindow(fraction: 0.35, resetsAt: reset))
        #expect(points.map(\.fraction) == [0, 0.2, 0.35])
        #expect(points.first?.date == start)
        #expect(UsageHistory().sessionSeries(for: UsageWindow(fraction: 0.35, resetsAt: reset)).isEmpty)
    }

    @Test func theWeekSplitsRisesByDayAndIgnoresDrops() throws {
        let start = reset.addingTimeInterval(-7 * 24 * 3600)
        let day: TimeInterval = 24 * 3600
        let samples = [(3600.0, 0.10), (day + 7200, 0.15), (day + 18000, 0.20), (2 * day + 3600, 0.18), (2 * day + 10800, 0.25)]
        let history = UsageHistory(samples: samples.map { UsageSample(date: start.addingTimeInterval($0), session: nil, week: $1) })
        let week = try #require(history.weekSeries(for: UsageWindow(fraction: 0.25, resetsAt: reset), now: start.addingTimeInterval(2 * day + 14400)))
        #expect(abs(week.before - 0.10) < 1e-9)
        let used = week.days.map(\.used)
        #expect(used[0] == 0)
        #expect(abs((used[1] ?? 0) - 0.10) < 1e-9)
        #expect(abs((used[2] ?? 0) - 0.07) < 1e-9)
        #expect(used[3 ... 6].allSatisfy { $0 == nil })
    }
}
