import KelpieCore
import Testing

struct CheckOutcomeTests {
    /// The sidebar counts and the inspector list read the same states, so they must never disagree.
    @Test(arguments: [
        ("SUCCESS", CheckOutcome.passed),
        ("NEUTRAL", .passed),
        ("FAILURE", .failing),
        ("ERROR", .failing),
        ("TIMED_OUT", .failing),
        ("CANCELLED", .failing),
        ("ACTION_REQUIRED", .failing),
        ("STARTUP_FAILURE", .failing),
        ("SKIPPED", .skipped),
        ("STALE", .skipped),
        ("PENDING", .running),
        ("EXPECTED", .running),
        ("QUEUED", .running),
        ("IN_PROGRESS", .running),
        ("SOMETHING_NEW", .running),
    ])
    func eachGitHubStateHasOneOutcome(state: String, outcome: CheckOutcome) {
        #expect(CheckOutcome(github: state) == outcome)
    }

    /// GitHub can keep the conclusion of an earlier attempt on a run that started again.
    @Test(arguments: ["QUEUED", "IN_PROGRESS", "WAITING"])
    func aRunThatHasNotCompletedIsRunningWhateverItsConclusion(status: String) {
        #expect(CheckOutcome(status: status, conclusion: "FAILURE") == .running)
    }

    @Test func aCompletedRunTakesItsConclusion() {
        #expect(CheckOutcome(status: "COMPLETED", conclusion: "FAILURE") == .failing)
        #expect(CheckOutcome(status: "COMPLETED", conclusion: nil) == .running)
    }

    @Test func countsAddEachOutcomeToItsBucket() {
        var counts = CheckCounts()

        counts.add(.failing, count: 2)
        counts.add(.running)
        counts.add(.passed, count: 3)
        counts.add(.skipped)

        #expect(counts == CheckCounts(passed: 3, failed: 2, pending: 1, skipped: 1))
    }
}
