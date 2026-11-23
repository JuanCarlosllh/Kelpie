@testable import KelpieUI
import Testing

struct FolderPresenceTests {
    private let start = ContinuousClock.now

    private func presence(counting checks: Counter) -> FolderPresence {
        var presence = FolderPresence()
        presence.check = { path in
            checks.count += 1
            return path == "/here"
        }
        return presence
    }

    @Test func aFolderIsCheckedOnceWhileTheAnswerIsFresh() {
        let checks = Counter()
        var presence = presence(counting: checks)
        let first = presence.exists("/here", at: start)
        let again = presence.exists("/here", at: start + .seconds(1))
        let gone = presence.exists("/gone", at: start + .seconds(1))
        #expect([first, again, gone] == [true, true, false])
        #expect(checks.count == 2)
    }

    @Test func anOldAnswerIsCheckedAgain() {
        let checks = Counter()
        var presence = presence(counting: checks)
        _ = presence.exists("/here", at: start)
        _ = presence.exists("/here", at: start + FolderPresence.maxAge + .milliseconds(1))
        #expect(checks.count == 2)
    }

    @Test func forgettingChecksAgainAtOnce() {
        let checks = Counter()
        var presence = presence(counting: checks)
        _ = presence.exists("/here", at: start)
        presence.forget()
        _ = presence.exists("/here", at: start)
        #expect(checks.count == 2)
    }
}

private final class Counter {
    var count = 0
}
