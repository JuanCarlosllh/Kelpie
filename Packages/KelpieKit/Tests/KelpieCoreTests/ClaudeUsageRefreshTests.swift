import Foundation
import KelpieCore
import Testing

struct ClaudeUsageRefreshTests {
    private let start = ContinuousClock.now
    private let usage = ClaudeUsage(session: UsageWindow(fraction: 0.4, resetsAt: nil), week: UsageWindow(fraction: 0.1, resetsAt: nil))

    @Test func aPollWaitsFiveMinutesAndAnAskOne() {
        var refresh = ClaudeUsageRefresh()
        #expect(refresh.isDue(now: start))
        refresh.apply(usage, at: start, date: .now)
        #expect(!refresh.isDue(now: start + .seconds(299)))
        #expect(refresh.isDue(now: start + .seconds(300)))
        #expect(!refresh.isDue(now: start + .seconds(59), asked: true))
        #expect(refresh.isDue(now: start + .seconds(60), asked: true))
    }

    @Test func aFailureKeepsTheLastUsageAndIsReportedOnce() {
        var refresh = ClaudeUsageRefresh()
        refresh.apply(usage, at: start, date: .now)
        let first = refresh.fail(.unreachable, at: start + .seconds(300))
        let again = refresh.fail(.unreachable, at: start + .seconds(600))
        #expect(first && !again)
        #expect(refresh.usage == usage && refresh.error == .unreachable)
        refresh.apply(usage, at: start + .seconds(900), date: .now)
        #expect(refresh.error == nil)
    }

    @Test func aRateLimitWaitsAsLongAsAsked() {
        var refresh = ClaudeUsageRefresh()
        refresh.fail(.rateLimited(retryAfter: .seconds(900)), at: start)
        #expect(!refresh.isDue(now: start + .seconds(899), asked: true))
        #expect(refresh.isDue(now: start + .seconds(900), asked: true))
    }

    @Test func refusalsWithoutAWaitBackOffToHalfAnHour() {
        var refresh = ClaudeUsageRefresh()
        var now = start
        for expected in [300, 600, 1200, 1800, 1800] {
            refresh.fail(.rateLimited(retryAfter: nil), at: now)
            #expect(!refresh.isDue(now: now + .seconds(expected - 1), asked: true))
            #expect(refresh.isDue(now: now + .seconds(expected), asked: true))
            now += .seconds(expected)
        }
    }

    @Test func aLoginProblemIsAskedAgainAfterAMinuteWhenAsked() {
        var refresh = ClaudeUsageRefresh()
        refresh.fail(.expired, at: start)
        #expect(!refresh.isDue(now: start + .seconds(59), asked: true))
        #expect(refresh.isDue(now: start + .seconds(60), asked: true))
    }
}

struct ClaudeUsageTests {
    @Test(arguments: [(0.0, UsageLevel.normal), (0.749, .normal), (0.75, .warning), (0.899, .warning), (0.9, .critical), (1.2, .critical)])
    func levelsFollowTheFraction(fraction: Double, level: UsageLevel) {
        #expect(UsageWindow(fraction: fraction, resetsAt: nil).level == level)
    }

    @Test func percentRounds() {
        #expect(UsageWindow(fraction: 0.426, resetsAt: nil).percent == 43)
        #expect(UsageWindow(fraction: 0.004, resetsAt: nil).percent == 0)
    }

    @Test(arguments: zip(
        [("pro", nil), ("max", "default_claude_max_20x"), ("team", "default_claude_max_5x"), (nil, nil), ("max", "max")] as [(String?, String?)],
        ["Pro", "Max 20x", "Team · Max 5x", nil, "Max"] as [String?],
    ))
    func planTitles(plan: (subscription: String?, tier: String?), title: String?) {
        #expect(ClaudePlan(subscription: plan.subscription, tier: plan.tier).title == title)
    }

    @Test func extraUsageAmountsUseTheExponent() {
        let extra = ExtraUsage(used: 2611, limit: 500_000, currency: "EUR", exponent: 2)
        #expect(extra.amount(extra.used) == Decimal(string: "26.11"))
        #expect(extra.fraction == 2611.0 / 500_000)
        #expect(ExtraUsage(used: 5, limit: nil, currency: "USD", exponent: 2).fraction == nil)
    }

    @Test func theSettingShowsTheUsageByDefault() throws {
        #expect(ClaudeUsageVisibility().isShown)
        let off = try SettingValues().setting(SettingDescriptor.showClaudeUsage.key, to: "false", themes: .bundled)
        #expect(!ClaudeUsageVisibility(values: off).isShown)
    }
}
