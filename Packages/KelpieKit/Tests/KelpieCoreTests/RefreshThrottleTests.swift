import KelpieCore
import Testing

struct RefreshThrottleTests {
    private let start = ContinuousClock.now

    @Test func aBurstFiresOnceAfterTheDelay() {
        var throttle = RefreshThrottle()
        let first = throttle.event(at: start)
        let later = throttle.event(at: start + .milliseconds(300))
        #expect(first == start + RefreshThrottle.delay)
        #expect(later == nil)
    }

    @Test func anEventDuringARunAsksForOneMoreRun() {
        var throttle = RefreshThrottle()
        _ = throttle.event(at: start)
        throttle.fire()
        let during = throttle.event(at: start + .milliseconds(600))
        let again = throttle.event(at: start + .milliseconds(650))
        let next = throttle.finished(at: start + .milliseconds(700))
        #expect(during == nil)
        #expect(again == nil)
        #expect(next == start + .milliseconds(700) + RefreshThrottle.delay)
    }

    @Test func aQuietRunEndsWithoutAnotherOne() {
        var throttle = RefreshThrottle()
        _ = throttle.event(at: start)
        throttle.fire()
        #expect(throttle.finished(at: start + .milliseconds(600)) == nil)
        #expect(throttle.event(at: start + .seconds(2)) == start + .seconds(2) + RefreshThrottle.delay)
    }

    /// A formatter writing every 100 ms must not keep the list stale while the agent works.
    @Test func aSteadyStreamStillRefreshesEveryDelayAndRun() {
        var throttle = RefreshThrottle()
        var due: ContinuousClock.Instant?
        var runs = 0
        var now = start
        while now < start + .seconds(3) {
            if let fire = throttle.event(at: now) { due = fire }
            if let fire = due, now >= fire {
                throttle.fire()
                runs += 1
                due = throttle.finished(at: now + .milliseconds(50))
            }
            now += .milliseconds(100)
        }
        #expect(runs >= 5)
    }
}
