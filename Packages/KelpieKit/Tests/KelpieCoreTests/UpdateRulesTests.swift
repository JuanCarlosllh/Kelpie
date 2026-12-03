import Foundation
import KelpieCore
import Testing

struct SemanticVersionTests {
    @Test(arguments: [("v1.2.3", "1.2.3"), ("0.10.0", "0.10.0"), ("v0.0.0", "0.0.0")])
    func aTagOrAVersionReadsAsThreeNumbers(text: String, printed: String) {
        #expect(SemanticVersion(text)?.description == printed)
    }

    @Test(arguments: ["1.2", "1.2.3.4", "v1.2.x", "1..3", "", "+1.2.3", "1.-2.3", "١.2.3", "vv1.2.3", "1.2.3-beta"])
    func anythingElseIsRefused(text: String) {
        #expect(SemanticVersion(text) == nil)
    }

    @Test func numbersCompareAsNumbersNotAsText() throws {
        #expect(try #require(SemanticVersion("0.10.0")) > #require(SemanticVersion("0.9.9")))
        #expect(try #require(SemanticVersion("1.0.0")) > #require(SemanticVersion("0.99.99")))
        #expect(SemanticVersion("v2.0.1") == SemanticVersion("2.0.1"))
    }
}

struct UpdateRefreshTests {
    private let start = ContinuousClock.now

    @Test func aCheckIsDueAtOnceThenEveryFourHours() {
        var refresh = UpdateRefresh()
        #expect(refresh.isDue(now: start))
        refresh.succeed(at: start)
        #expect(!refresh.isDue(now: start + .seconds(4 * 3600 - 1)))
        #expect(refresh.isDue(now: start + .seconds(4 * 3600)))
    }

    @Test func failuresBackOffUpToTheInterval() {
        var refresh = UpdateRefresh()
        var now = start
        for minutes in [10, 20, 40, 80, 160, 240, 240] {
            refresh.fail(.unreachable, at: now)
            #expect(!refresh.isDue(now: now + .seconds(minutes * 60 - 1)))
            #expect(refresh.isDue(now: now + .seconds(minutes * 60)))
            now += .seconds(minutes * 60)
        }
    }

    @Test func anErrorIsReportedOnceAndASuccessClearsIt() {
        var refresh = UpdateRefresh()
        let first = refresh.fail(.unreachable, at: start)
        let again = refresh.fail(.unreachable, at: start)
        let other = refresh.fail(.rateLimited, at: start)
        #expect(first && !again && other)
        refresh.succeed(at: start)
        #expect(refresh.error == nil)
        #expect(!refresh.isDue(now: start))
    }

    @Test func updatesAreAutomaticUntilTurnedOff() throws {
        #expect(UpdateRefresh.isAutomatic(SettingValues()))
        #expect(try !UpdateRefresh.isAutomatic(SettingValues().setting(SettingDescriptor.updateAutomatically.key, to: "false")))
    }
}

struct RestartRuleTests {
    @Test(arguments: [
        (isActive: true, inputIdle: 299.0, inactiveFor: 0.0, unsaved: false, allows: false),
        (isActive: true, inputIdle: 300.0, inactiveFor: 0.0, unsaved: false, allows: true),
        (isActive: false, inputIdle: 0.0, inactiveFor: 119.0, unsaved: false, allows: false),
        (isActive: false, inputIdle: 0.0, inactiveFor: 120.0, unsaved: false, allows: true),
        (isActive: true, inputIdle: 9999.0, inactiveFor: 0.0, unsaved: true, allows: false),
        (isActive: false, inputIdle: 9999.0, inactiveFor: 9999.0, unsaved: true, allows: false),
    ])
    func kelpieRestartsOnlyWhileNobodyUsesItAndNothingIsUnsaved(
        isActive: Bool, inputIdle: TimeInterval, inactiveFor: TimeInterval, unsaved: Bool, allows: Bool,
    ) {
        #expect(RestartRule.allows(isActive: isActive, inputIdle: inputIdle, inactiveFor: inactiveFor, hasUnsavedEdits: unsaved) == allows)
    }
}
