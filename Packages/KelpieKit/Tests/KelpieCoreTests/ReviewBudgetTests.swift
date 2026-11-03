import KelpieCore
import Testing

/// A review reads every file's patch and texts at once, so the budget is what bounds its memory.
struct ReviewBudgetTests {
    private let mib = 1 << 20

    @Test func filesThatFitLoadInSectionOrder() {
        let chosen = ReviewBudget.choose(sides: [(old: 10, new: 20), (old: 0, new: 5), (old: 7, new: 0)])
        #expect(chosen.choices == [.load, .load, .load])
        #expect(chosen.more == 0)
    }

    /// Skipping only the file that does not fit keeps the small files after a large one.
    @Test func aFileThatDoesNotFitIsLeftOutAndTheNextStillLoads() {
        let chosen = ReviewBudget.choose(sides: [(old: 3 * mib, new: 3 * mib), (old: 2 * mib, new: 2 * mib), (old: 1 * mib, new: 1 * mib)])
        #expect(chosen.choices == [.load, .leftOut, .load])
    }

    @Test func aSideOverTheLimitAloneIsTooLargeAndCostsNothing() {
        let chosen = ReviewBudget.choose(sides: [(old: 0, new: 8 * mib + 1), (old: 4 * mib, new: 4 * mib)])
        #expect(chosen.choices == [.tooLarge, .load])
    }

    /// Binary files show no text, so they never use the budget.
    @Test func aBinaryFileLoadsForFree() {
        let chosen = ReviewBudget.choose(sides: [nil, (old: 4 * mib, new: 4 * mib)])
        #expect(chosen.choices == [.load, .load])
    }

    @Test func filesPastTheFileLimitAreCountedNotChosen() {
        let chosen = ReviewBudget.choose(sides: Array(repeating: (old: 1, new: 1), count: ReviewBudget.files + 3))
        #expect(chosen.choices.count == ReviewBudget.files)
        #expect(chosen.more == 3)
    }

    @Test func anEmptyReviewChoosesNothing() {
        let chosen = ReviewBudget.choose(sides: [])
        #expect(chosen.choices.isEmpty)
        #expect(chosen.more == 0)
    }
}
