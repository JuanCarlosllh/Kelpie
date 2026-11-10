import Foundation
import KelpieCore
import Testing

struct ToolActivityTests {
    private let terminal = TerminalID(rawValue: 1)
    private let now = Date(timeIntervalSince1970: 10000)

    @Test func eachStartLandsInTheBucketOfItsAge() {
        var activity = ToolActivity()
        for age in [1.0, 2, 14, 16, 59, 239] {
            activity.note(now.addingTimeInterval(-age), for: terminal)
        }

        let buckets = activity.buckets(of: terminal, now: now, count: 16, width: 15)

        #expect(buckets.count == 16)
        #expect(buckets[15] == 3)
        #expect(buckets[14] == 1)
        #expect(buckets[12] == 1)
        #expect(buckets[0] == 1)
        #expect(buckets.reduce(0, +) == 6)
    }

    @Test func startsOlderThanTheBucketsOrInTheFutureCountNothing() {
        var activity = ToolActivity()
        activity.note(now.addingTimeInterval(-250), for: terminal)
        activity.note(now.addingTimeInterval(5), for: terminal)

        #expect(activity.buckets(of: terminal, now: now).allSatisfy { $0 == 0 })
    }

    @Test func aNewStartDropsStartsOlderThanFiveMinutesAndARepeatCountsOnce() {
        var activity = ToolActivity()
        activity.note(now.addingTimeInterval(-400), for: terminal)
        activity.note(now, for: terminal)
        activity.note(now, for: terminal)

        #expect(activity.buckets(of: terminal, now: now.addingTimeInterval(150), count: 2, width: 300) == [0, 1])
        #expect(activity.buckets(of: terminal, now: now).reduce(0, +) == 1)
    }

    @Test func aForgottenTerminalHasNoActivity() {
        var activity = ToolActivity()
        activity.note(now, for: terminal)
        activity.forget(terminal)

        #expect(activity.buckets(of: terminal, now: now).reduce(0, +) == 0)
        #expect(activity == ToolActivity())
    }
}
