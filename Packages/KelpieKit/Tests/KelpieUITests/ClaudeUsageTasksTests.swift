import Foundation
import KelpieCore
@testable import KelpieUI
import Synchronization
import Testing

final class FakeUsage: ClaudeUsageFinding {
    private let replies: Mutex<[Result<ClaudeUsage, ClaudeUsageError>]>
    private let asked = Mutex(0)

    init(_ replies: [Result<ClaudeUsage, ClaudeUsageError>]) {
        self.replies = Mutex(replies)
    }

    var count: Int {
        asked.withLock { $0 }
    }

    func usage() async throws(ClaudeUsageError) -> ClaudeUsage {
        asked.withLock { $0 += 1 }
        let reply = replies.withLock { $0.count > 1 ? $0.removeFirst() : $0[0] }
        return try reply.get()
    }
}

@MainActor
struct ClaudeUsageTasksTests {
    private let usage = ClaudeUsage(
        session: UsageWindow(fraction: 0.52, resetsAt: nil), week: UsageWindow(fraction: 0.09, resetsAt: nil),
        plan: ClaudePlan(subscription: "max", tier: nil),
    )

    private func started(_ finder: FakeUsage) async -> ClaudeUsageTasks {
        let tasks = ClaudeUsageTasks()
        tasks.start(finder: finder) { false }
        await settle { tasks.refresh.updatedAt != nil || tasks.refresh.error != nil }
        return tasks
    }

    private func settle(until done: () -> Bool) async {
        for _ in 0 ..< 200 where !done() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func startingReadsTheUsageOnceAndStateReportsIt() async {
        let finder = FakeUsage([.success(usage)])
        let tasks = await started(finder)
        #expect(finder.count == 1)
        let snapshot = tasks.snapshot(popover: nil)
        #expect(snapshot.usage == usage && snapshot.isShown && snapshot.problem == nil && snapshot.popover == nil)
    }

    @Test func anAskWithinAMinuteIsNotSent() async {
        let finder = FakeUsage([.success(usage)])
        let tasks = await started(finder)
        await tasks.ask(asked: true)
        #expect(finder.count == 1)
    }

    @Test func aFailureKeepsTheLastUsageAndShowsTheProblem() async {
        let finder = FakeUsage([.failure(.expired)])
        let tasks = await started(finder)
        #expect(tasks.usage == nil)
        #expect(tasks.snapshot(popover: nil).problem == ClaudeUsageError.expired.description)
    }

    @Test func aHiddenBadgeAsksNothing() async {
        let finder = FakeUsage([.success(usage)])
        let tasks = ClaudeUsageTasks()
        tasks.visibility = ClaudeUsageVisibility(isShown: false)
        tasks.start(finder: finder) { true }
        await tasks.ask(asked: true)
        #expect(finder.count == 0)
        #expect(!tasks.snapshot(popover: nil).isShown)
    }
}

struct UsageTextTests {
    private let locale = Locale(identifier: "en_US")
    private let utc = TimeZone(identifier: "UTC") ?? .gmt
    private let now = Date(timeIntervalSince1970: 1_794_221_220)

    @Test func aResetWithinADayCountsDown() {
        let reset = now.addingTimeInterval(2 * 3600 + 13 * 60)
        #expect(UsageText.reset(reset, now: now, locale: locale, timeZone: utc) == "Resets in 2 hr, 13 min, at 1:00\u{202F}PM")
    }

    @Test func aResetDaysAwayNamesTheDay() {
        let reset = Date(timeIntervalSince1970: 1_794_650_400)
        #expect(UsageText.reset(reset, now: now, locale: locale, timeZone: utc) == "Resets Saturday at 10:00\u{202F}AM")
    }

    @Test func aPastResetSaysNow() {
        #expect(UsageText.reset(now.addingTimeInterval(-5), now: now, locale: locale) == "Resets now")
    }

    @Test func extraUsageShowsUsedOfLimit() {
        let extra = ExtraUsage(used: 2611, limit: 500_000, currency: "EUR", exponent: 2)
        #expect(UsageText.extra(extra, locale: locale) == "€26.11 of €5,000.00")
        #expect(UsageText.extra(ExtraUsage(used: 150, limit: nil, currency: "USD", exponent: 2), locale: locale) == "$1.50 used")
    }

    @Test func missingWindowsShowADash() {
        #expect(UsageText.percent(nil) == "–")
        #expect(UsageText.percent(UsageWindow(fraction: 0.52, resetsAt: nil)) == "52%")
    }
}
